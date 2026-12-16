# Arquitectura

Navegador para Mac, minimalista, rápido y seguro. Este documento es la referencia para cualquier persona o agente que escriba código acá.

## Principios

1. **Core chico, features enchufables.** El core es lo mínimo para navegar. Todo lo demás es un módulo que se puede sacar sin romper nada.
2. **La página ocupa casi toda la ventana.** Nada de botones fijos. Las acciones viven en la command bar, en atajos y en Settings.
3. **Nativo.** Swift 6, AppKit para la ventana, SwiftUI para Settings y vistas chicas. Motor: WebKit del sistema (`WKWebView`).
4. **Sin telemetría, sin cuenta, sin servidor propio.**
5. **Lógica testeable sin Mac.** El modelo y las reglas no importan AppKit ni WebKit, así los tests corren en Linux y en CI.

## Capas

```
┌──────────────────────────────────────────────┐
│ App (target de Xcode, finito)                │  arma todo y registra features
├──────────────────────────────────────────────┤
│ UI: Shell · Sidebar · CommandBar · Settings  │  AppKit / SwiftUI
├──────────────────────────────────────────────┤
│ Features (módulos opcionales)                │  AdBlock, DarkPages, Split, MCP...
├──────────────────────────────────────────────┤
│ WebEngine (adaptador de WebKit)              │  WKWebView, data stores, scripts
├──────────────────────────────────────────────┤
│ BrowserCore (Swift puro)                     │  modelo, estado, comandos, eventos
└──────────────────────────────────────────────┘
```

Regla de dependencias: cada capa solo conoce a las de abajo. **El core nunca importa una feature. Una feature nunca importa otra feature.** Se hablan por eventos y por los puntos de extensión.

## Paquetes (Swift Package local)

| Paquete | Qué tiene | Importa |
|---|---|---|
| `BrowserCore` | `Profile`, `Space`, `Tab`, `Favorite`, `BrowserState`, `CommandRegistry`, `EventBus`, `SettingsStore`, protocolos de persistencia | solo Foundation |
| `WebEngine` | `WebPage` (envuelve un `WKWebView`), un `WKWebsiteDataStore` por perfil, inyección de scripts y reglas de contenido, snapshots para hibernar | BrowserCore, WebKit |
| `BrowserUI` | ventana, sidebar, command bar, grilla de favoritos, Settings | BrowserCore, WebEngine, AppKit, SwiftUI |
| `Features/<Nombre>` | una carpeta y un target por feature | BrowserCore, WebEngine, `FeatureKit` |
| `FeatureKit` | el protocolo `BrowserFeature` y los puntos de extensión | BrowserCore, WebEngine |

## Core (lo que siempre está)

1. **Ventana y sidebar.** Sidebar a la izquierda o a la derecha (setting). Se oculta y muestra con atajo (⌘S) y con el gesto de llevar el mouse al borde.
2. **Tabs.** Una `WebPage` por tab. Ciclo de vida: `active → background → hibernated`.
3. **Hibernación.** Una tab que no usás hace N minutos (setting, por defecto 15) guarda un snapshot y libera su `WKWebView`. Al volver se recrea y recarga. Las tabs que suenan o tienen formularios a medio llenar no se hibernan.
4. **Command bar (⌘T / ⌘L).** Busca entre tabs abiertas, favoritos e historial, abre URLs y busca en Google. Las features le agregan comandos.
5. **Perfiles.** Cada perfil tiene su propio `WKWebsiteDataStore(forIdentifier:)`, o sea cookies y sesiones separadas. Personal y laboral desde el día 1.
6. **Favoritos en grilla.** Cuadraditos arriba de la sidebar, por perfil.
7. **Settings nativas.** Ventana de Settings de macOS. Cada feature aporta su propia sección.
8. **Export / backup.** Exporta un perfil a un archivo y lo importa en otra Mac. Sin sync.
9. **Contraseñas y passkeys de Apple.** Ver "Riesgos".

## Cómo se enchufa una feature

```swift
public protocol BrowserFeature {
    static var id: String { get }              // "adblock"
    static var displayName: String { get }
    var isEnabledByDefault: Bool { get }

    func register(in context: FeatureContext)  // se llama una vez al arrancar
}
```

`FeatureContext` da acceso solo a puntos de extensión, nunca a la UI ni al estado interno directamente:

| Punto de extensión | Para qué |
|---|---|
| `commands` | agregar comandos a la command bar y atajos |
| `settings` | agregar una sección a Settings (vista SwiftUI) |
| `page.userScripts` | inyectar JS en las páginas (en un content world propio) |
| `page.contentRules` | reglas de bloqueo compiladas de WebKit |
| `page.navigationPolicy` | decidir a dónde va un link (perfil, espacio, bloquear) |
| `events` | escuchar `tabOpened`, `tabClosed`, `navigationFinished`, `profileChanged`, etc. |
| `sidebar.sections` | agregar una sección a la sidebar |
| `storage` | guardar datos propios, en una carpeta por feature y por perfil |

Las features se registran en un solo archivo, `App/Features.swift`. Para sacar una feature: borrar su línea y su carpeta. El resto compila igual.

Cada feature se puede apagar desde Settings. Apagada, no inyecta nada ni escucha nada.

## Cómo encajan las features que hablamos

| Feature | Punto de extensión principal |
|---|---|
| Split view (2 tabs) | `sidebar.sections` + un layout de contenido que provee BrowserUI |
| Ad blocker | `page.contentRules` |
| Modo oscuro forzado | `page.userScripts` (Dark Reader) |
| Rechazar carteles de cookies | `page.userScripts` (Autoconsent) |
| Links que siempre abren en un perfil | `page.navigationPolicy` |
| Espacios dentro de un perfil | `sidebar.sections` + `storage` |
| Extensiones de Chrome | `WKWebExtensionController` (macOS 15.4+), feature propia |
| Perfil para agentes + MCP | perfil normal marcado como "agente" + servidor MCP local que solo ve ese perfil |
| Modo lectura | `commands` + `page.userScripts` (Readability) |
| Panel por sitio | `commands` + `storage` + `page.navigationPolicy` |
| Mini player, Now Playing | `events` + `sidebar.sections` |

Si una feature nueva no entra en ningún punto de extensión, primero se agrega el punto en `FeatureKit` (chico, genérico), después la feature.

## Datos

```
~/Library/Application Support/<App>/
  Settings.json
  Profiles.json
  Profiles/<profile-id>/
    Library.json        # favoritos, espacios, tabs fijadas
    Session.json        # tabs abiertas
    History.sqlite      # cuando llegue
    Features/<feature-id>/...
```

- Escrituras atómicas y con debounce. Un archivo que no se puede leer se aparta, nunca se pisa.
- Cookies y sitios los guarda WebKit en el data store de cada perfil.
- Export = un archivo comprimido con la carpeta del perfil (sin cookies, salvo que lo pidas).

## Seguridad

- Hardened Runtime y firma con Developer ID. App Sandbox donde WebKit lo permita.
- Las páginas ya corren en procesos separados de WebKit.
- Los scripts de cada feature corren en su propio `WKContentWorld`, aislados de la página.
- El servidor MCP está apagado por defecto, escucha solo en local y solo ve el perfil de agentes. Nunca contraseñas ni ventanas privadas.
- Nada sale a internet salvo lo que abrís, sugerencias de búsqueda (apagables) y listas de bloqueo si activás el ad blocker.

## Riesgos conocidos

1. **Passkeys:** necesitan el entitlement `com.apple.developer.web-browser.public-key-credential`, que Apple aprueba a mano. Requiere cuenta de Apple Developer. Pedirlo al principio.
2. **Apple Passwords:** Safari no comparte su llavero con otras apps. Camino a probar: la extensión oficial de iCloud Passwords vía `WKWebExtensionController` y native messaging. Plan B: guardar contraseñas como ítems del Llavero propios.
3. **DRM (Netflix, Spotify):** WebKit soporta FairPlay, pero algunos sitios miran el user agent. Probar temprano.
4. **Compilar:** hace falta una Mac con Xcode. `BrowserCore` se puede testear en Linux.

## Estructura del repo

```
App/                      # target de Xcode, arranque y Features.swift
Packages/
  BrowserCore/
  WebEngine/
  FeatureKit/
  BrowserUI/
  Features/
    AdBlock/
    DarkPages/
    ...
docs/
project.yml               # XcodeGen
```

## Orden de construcción

1. Ventana + `WKWebView` + sidebar con tabs
2. Command bar
3. Perfiles + export
4. Favoritos + hibernación
5. Contraseñas y passkeys
6. `FeatureKit` y la primera feature (ad blocker) para validar los puntos de extensión

## Referencias

- [Zigzag](https://github.com/ZigaoWang/zigzag) (Apache-2.0): navegador Swift + WebKit con casi todas estas features. Se puede leer y copiar piezas puntuales respetando la licencia.
- [passkeys.dev para macOS](https://passkeys.dev/docs/reference/macos/)
