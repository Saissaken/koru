#!/usr/bin/env python3
"""Fails when a tracked file has Spanish text. The project is written in English: code, comments,
docs, release notes and test data. Translations live only in String Catalogs (*.xcstrings).

Flags ¿, ¡, words with ñ, and words that are Spanish and not English. Vendored code and binary files are
skipped. A line that really needs one (a test for diacritics, say) ends with `english-check: ignore`.
"""
import re
import subprocess
import sys

SKIP = re.compile(r"\.(xcstrings|png|jpg|jpeg|gif|icns|ico|svg|pdf|zip|car)$|/autoconsent|\.icon/|^scripts/english-check\.py$|^App/hsts-preload\.txt$")
# ¿ and ¡ anywhere; ñ inside a word (año, pestaña), not as a lone character in UTF-8 test data.
MARKS = re.compile(r"[¿¡]|[^\W\d_]+[ñÑ][^\W\d_]*|[ñÑ][^\W\d_]+")
WORDS = re.compile(r"(?<![\w-])(?:" + "|".join("""
    también está están estás pestaña pestañas página páginas usuario usuarios cuando donde pero ahora
    hacer tiene tienen puede pueden nuevo nueva nuevos sitio sitios ventana ventanas agregar borrar
    abrir cerrar después siempre nunca aquí acá según gracias hola arreglar falta listo porque más
    qué cómo cuál vos tenés querés entonces ejemplo todavía mientras usar archivo archivos carpeta
    descargas ajustes configuración navegador perfiles favoritos pantalla botón buscar búsqueda
    """.split()) + r")(?![\w-])", re.IGNORECASE)
IGNORE = "english-check: ignore"


def main():
    files = subprocess.run(["git", "ls-files"], capture_output=True, text=True, check=True).stdout.splitlines()
    found = []
    for path in files:
        if SKIP.search(path):
            continue
        try:
            with open(path, encoding="utf-8") as handle:
                lines = handle.read().splitlines()
        except (UnicodeDecodeError, OSError):
            continue
        for number, line in enumerate(lines, 1):
            if IGNORE in line:
                continue
            if MARKS.search(line) or WORDS.search(line):
                found.append(f"{path}:{number}: {line.strip()[:160]}")
    if found:
        print("Spanish text in the repository. Write it in English (translations go in String Catalogs):")
        print("\n".join(found))
        return 1
    print(f"English check: {len(files)} files, no Spanish found.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
