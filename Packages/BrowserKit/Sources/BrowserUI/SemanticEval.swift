#if DEBUG
import BrowserCore
import Foundation
import NaturalLanguage

/// How well search by meaning finds pages, with each of Apple's models, on a fixed set of pages
/// in English and Spanish. Part of the `-Benchmark YES` run, so a change of model, text or
/// threshold shows in numbers. Lower is better for every metric:
///
/// - `app.semantic.recallMiss.<model>`: queries whose page isn't in the model's top 3.
/// - `app.semantic.shownMiss.<model>`: queries whose page ⌘T wouldn't show (`SemanticRanking`).
/// - `app.semantic.falseRelated.<model>`: queries about nothing here that still show a page.
/// - `app.semantic.embedQuery`: time to read one query with the model ⌘T uses.
@MainActor
enum SemanticEval {
    static let pages: [(title: String, text: String)] = [
        ("How to make sourdough bread at home", "Feed your starter, mix flour and water, let the dough rise overnight and bake it in a hot Dutch oven."),
        ("Receta de tortilla de patatas", "Huevos, patatas y cebolla a fuego lento; se le da la vuelta con un plato."),
        ("Swift concurrency: actors and tasks", "Learn how async/await, actors and structured concurrency keep data races out of your Swift code."),
        ("Cómo invertir tus ahorros: depósitos y fondos", "Comparamos tasas de interés, riesgo y liquidez para tus ahorros."),  // english-check: ignore
        ("Best hiking trails in the Alps", "Mont Blanc, the Matterhorn and the Dolomites: routes, difficulty and when to go."),
        ("The science of sleep and memory", "Deep sleep consolidates what you learned during the day; skipping it hurts recall."),
        ("Champions League final highlights", "Goals, saves and the penalty shootout from last night's football final."),
        ("Apartment for rent in central Madrid", "Two bedrooms, balcony, near the metro. Monthly rent and expenses included."),
        ("Kubernetes deployment tutorial", "Write a deployment manifest, expose it with a service and roll out new versions without downtime."),
        ("Tratamiento para el dolor de espalda", "Ejercicios de estiramiento, postura y cuándo consultar al traumatólogo por una lumbalgia."),
        ("Cheap flights to Tokyo", "Compare airfares, layovers and the best months to fly to Japan."),
        ("Guitar chords for beginners", "Learn G, C, D and E minor and strum your first songs on an acoustic guitar."),
        ("Climate change and rising sea levels", "Melting ice sheets and warmer oceans are pushing coastlines inland."),
        ("Cómo cuidar las plantas de interior", "Riego, luz indirecta y abono para que tus plantas crezcan sanas."),  // english-check: ignore
        ("Electric cars compared: range and charging", "Battery size, fast charging speed and real-world range of this year's EVs."),
        ("Learn to play chess: openings", "The Italian game, the Sicilian defense and basic principles for the first ten moves."),
        ("Historia de la Revolución Francesa", "Los hechos de 1789 en París, la toma de la Bastilla y el fin de la monarquía."),
        ("Mortgage calculator", "Estimate your monthly payment from the loan amount, interest rate and term."),
        ("Machine learning crash course", "Neural networks, gradient descent and how models learn from data."),
        ("Vegan protein sources", "Lentils, chickpeas, tofu and seitan: how to get enough protein without meat."),
        ("Pop star world tour dates", "Concert schedule, ticket prices and stadiums for the world tour."),
        ("Cómo renovar el pasaporte", "Cita previa, requisitos y costo del trámite para renovar el pasaporte."),  // english-check: ignore
        ("Photography tips for night skies", "Long exposure, wide aperture and a tripod to capture the Milky Way."),
        ("Productivity: the Pomodoro technique", "Work in 25-minute focused blocks with short breaks to beat procrastination."),
        ("Dog training basics", "Teach your puppy to sit, stay and walk on a leash with positive reinforcement."),
        ("Presupuesto familiar en una hoja de cálculo", "Apunta ingresos y gastos del mes para ahorrar y controlar deudas."),
        ("Marathon training plan", "Sixteen weeks of long runs, tempo runs and rest days to finish 42 km."),
        ("Remote work tools for teams", "Video calls, shared documents and chat apps that keep distributed teams in sync."),
        ("Café de especialidad: cómo prepararlo bien", "Molienda, agua a 92 grados y tiempo de extracción para una buena taza."),  // english-check: ignore
        ("Wine pairing with steak", "Malbec, Cabernet and other reds that match a grilled ribeye."),
        ("Learn Spanish fast", "Daily practice, podcasts and conversation partners to become fluent."),
        ("Fix a leaking faucet", "Turn off the water, replace the washer and put the tap back together."),
    ]

    /// A query and the page (its place in `pages`) it should find. Some cross languages.
    static let queries: [(text: String, page: Int)] = [
        ("bake bread with a starter", 0), ("pan casero de masa madre", 0), ("spanish omelette recipe", 1),
        ("async await data races", 2), ("where to put my savings", 3), ("senderismo en los Alpes", 4),
        ("why do we need sleep to remember", 5), ("partido de fútbol final goles", 6), ("alquiler de piso en Madrid", 7),
        ("back pain exercises", 9), ("vuelos baratos a Japón", 10), ("learn to play guitar", 11),
        ("global warming oceans", 12), ("houseplant care", 13), ("coches eléctricos autonomía", 14),
        ("French Revolution 1789", 16), ("home loan monthly payment", 17), ("neural networks tutorial", 18),
        ("concert tickets", 20), ("how to renew my passport", 21), ("stop procrastinating", 23),
        ("teach my puppy", 24), ("correr una maratón", 26), ("which wine goes with steak", 29),
        ("arreglar un grifo que gotea", 31),  // english-check: ignore
    ]

    /// About nothing in `pages`: ⌘T should show no related page for these.
    static let unrelated = [
        "quantum entanglement explained", "medieval castle architecture", "volcano eruption in Iceland",
        "knitting a scarf pattern", "submarine sonar history",
        "cryptocurrency mining rigs", "ancient egyptian pyramids", "birdwatching binoculars guide",
        "origami crane instructions", "tennis serve technique",
    ]

    struct Result {
        var recallMisses = 0
        var shownMisses = 0
        var falseRelated = 0
    }

    /// One way of ranking, tried on the same vectors.
    struct Variant {
        var name: String
        var centered: Bool
        var tuning: SemanticRanking.Tuning
        /// Also a vector of the title alone; a page scores the better of its two.
        var dual = false
    }

    /// What ships (`hybrid`), what it improves on, and nearby settings, so the defaults are chosen
    /// from numbers. Only `hybrid` is recorded as metrics; the rest are printed.
    static var variants: [Variant] {
        let standard = SemanticRanking.Tuning.standard
        var list = [
            Variant(name: "hybrid", centered: true, tuning: standard),
            Variant(name: "raw", centered: false, tuning: .init(lexicalWeight: 0, minScore: 2.2, maxScoreGap: 0.6)),
            Variant(name: "centered", centered: true, tuning: .init(lexicalWeight: 0, minScore: 2.2, maxScoreGap: 1.0)),
        ]
        for weight: Float in [4, 6, 8] {
            for minScore: Float in [2.8, 3.2, 3.6] {
                for dual in [false, true] {
                    list.append(Variant(name: "\(dual ? "dual " : "")w\(weight) min\(minScore)", centered: true,
                                        tuning: .init(lexicalWeight: weight, minScore: minScore, maxScoreGap: standard.maxScoreGap), dual: dual))
                }
            }
        }
        return list
    }

    /// The eval's pages and queries read by one model.
    struct Embedded {
        var index: SemanticIndex
        /// The same pages, embedded by title only.
        var titles: SemanticIndex
        var queries: [(text: String, page: Int, vector: [Float]?)]
        var unrelated: [(text: String, vector: [Float])]
    }

    static func url(_ page: Int) -> URL { URL(string: "https://eval.koru.test/\(page)")! }

    static func measure(_ recorder: PerformanceRun.Recorder) async {
        await waitForContextualModel()
        var embedders: [(name: String, embedder: any SemanticEmbedder)] = []
        if let contextual = ContextualEmbedder() { embedders.append(("contextual", contextual)) }
        if let english = SentenceEmbedder(language: .english) { embedders.append(("sentence", english)) }
        for (name, embedder) in embedders {
            guard let embedded = embed(with: embedder) else { continue }
            for variant in variants {
                let result = evaluate(embedded, variant, verbose: variant.name == "hybrid")
                SmokeTest.say("  semantic \(name) \(variant.name): \(queries.count - result.recallMisses)/\(queries.count) in top 3, \(queries.count - result.shownMisses) shown, \(result.falseRelated)/\(unrelated.count) unrelated shown")
                guard variant.name == "hybrid" else { continue }
                recorder.record("app.semantic.recallMiss.\(name)", [Double(result.recallMisses)], unit: .count)
                recorder.record("app.semantic.shownMiss.\(name)", [Double(result.shownMisses)], unit: .count)
                recorder.record("app.semantic.falseRelated.\(name)", [Double(result.falseRelated)], unit: .count)
            }
        }
        var times: [Double] = []
        for (text, _) in queries {
            let start = ContinuousClock.now
            _ = await SemanticEngine.shared.embed(text)
            let elapsed = ContinuousClock.now - start
            times.append(Double(elapsed.components.seconds) * 1000 + Double(elapsed.components.attoseconds) / 1e15)
        }
        recorder.record("app.semantic.embedQuery", Array(times.dropFirst()))
    }

    static func embed(with embedder: any SemanticEmbedder) -> Embedded? {
        var index = SemanticIndex(modelID: embedder.modelID, dimension: embedder.dimension)
        var titles = index
        for (i, page) in pages.enumerated() {
            let text = SemanticText.compose(title: page.title, body: page.text)
            guard let vector = embedder.embed(text), let titleVector = embedder.embed(page.title) else { return nil }
            index.upsert(url(i), title: page.title, vector: vector, contentHash: SemanticText.hash(text), text: text)
            titles.upsert(url(i), title: page.title, vector: titleVector, contentHash: SemanticText.hash(page.title), text: text)
        }
        return Embedded(index: index, titles: titles,
                        queries: queries.map { ($0.text, $0.page, embedder.embed($0.text)) },
                        unrelated: unrelated.compactMap { text in embedder.embed(text).map { (text, $0) } })
    }

    /// Recall, what ⌘T would show, and false alarms, for one way of ranking.
    static func evaluate(_ embedded: Embedded, _ variant: Variant, verbose: Bool) -> Result {
        let index = embedded.index
        func hits(_ vector: [Float], _ text: String) -> [SemanticHit] {
            let found = index.search(vector, text: text, limit: 10, centered: variant.centered, lexicalWeight: variant.tuning.lexicalWeight)
            guard variant.dual else { return found }
            let byTitle = embedded.titles.search(vector, text: text, limit: 10, centered: variant.centered, lexicalWeight: variant.tuning.lexicalWeight)
            var best: [URL: SemanticHit] = [:]
            for hit in found + byTitle where hit.score > best[hit.url]?.score ?? -.infinity { best[hit.url] = hit }
            return best.values.sorted { $0.score > $1.score }
        }
        var result = Result()
        for query in embedded.queries {
            guard let vector = query.vector else {
                result.recallMisses += 1
                result.shownMisses += 1
                continue
            }
            let found = hits(vector, query.text)
            if !found.prefix(3).contains(where: { $0.url == url(query.page) }) { result.recallMisses += 1 }
            let shown = SemanticRanking.related(found, indexSize: index.count, tabs: [], tuning: variant.tuning)
            guard !shown.contains(where: { $0.pageURL == url(query.page) }) else { continue }
            result.shownMisses += 1
            if verbose {
                let rank = found.firstIndex { $0.url == url(query.page) }.map { "rank \($0 + 1) \(describe(found[$0]))" } ?? "not in top 10"
                SmokeTest.say("    missed \"\(query.text)\": \(rank); best was \(found.first.map(describe) ?? "-")")
            }
        }
        for query in embedded.unrelated {
            let found = hits(query.vector, query.text)
            guard !SemanticRanking.related(found, indexSize: index.count, tabs: [], tuning: variant.tuning).isEmpty else { continue }
            result.falseRelated += 1
            if verbose { SmokeTest.say("    unrelated \"\(query.text)\" showed \(found.first.map(describe) ?? "-")") }
        }
        return result
    }

    private static func describe(_ hit: SemanticHit) -> String {
        "\(hit.title) sim \(String(format: "%.2f", hit.similarity)) z \(String(format: "%.1f", hit.zScore)) words \(String(format: "%.2f", hit.lexical)) score \(String(format: "%.1f", hit.score))"
    }

    /// CI Macs may not have the contextual model's files yet: ask for them and wait a little.
    private static func waitForContextualModel() async {
        guard let model = NLContextualEmbedding(script: .latin), !model.hasAvailableAssets else { return }
        Task.detached { _ = await ContextualEmbedder.requestAssets() }
        for _ in 0..<45 {
            try? await Task.sleep(for: .seconds(1))
            if NLContextualEmbedding(script: .latin)?.hasAvailableAssets == true { return }
        }
        SmokeTest.say("  semantic: the contextual model isn't on this Mac; measuring the sentence model only")
    }
}
#endif
