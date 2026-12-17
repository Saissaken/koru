import AppKit
import BrowserCore
import FeatureKit
import Foundation

/// Natural-language commands: "close all YouTube tabs" in ⌘T, or `commandBar.ask` from the CLI.
extension BrowserModel {
    /// ⌘T offers "Ask Koru" only where Apple's model runs and the setting is on.
    /// Read when ⌘T opens rather than on every key.
    var canAsk: Bool { settings.naturalLanguageCommands && assistant.isModelAvailable }

    /// The command bar's results with the "Ask Koru" row, when the text reads like a request.
    func addingAsk(to suggestions: [CommandSuggestion], for text: String) -> [CommandSuggestion] {
        // Cheap checks first: this runs on every key.
        guard canAsk, let placement = CommandIntent.placement(for: text) else { return suggestions }
        // A question is for the page ("Ask About This Page"), unless it starts like an order.
        if placement != .top, AssistantQuestion.looksLikeQuestion(text) { return suggestions }
        return CommandIntent.insertingAsk(text, into: suggestions, commandTitles: commands.descriptors.map(\.title))
    }

    /// From the "Ask Koru" row: plans in the command bar and shows what happens next there.
    func startAsk(_ text: String) {
        Task {
            do {
                try await run(CommandInvocation(.commandBarAsk, ["text": .string(text)]))
            } catch is CancellationError {
                // Esc or new typing: the bar is already back to its results.
            } catch {
                // While planning, `ask` shows the reason in the bar. Once the bar has closed, a step failed.
                if commandBar == nil { showToast(String(describing: error), symbol: "exclamationmark.triangle.fill") }
            }
        }
    }

    /// `commandBar.ask`: plans, then runs a safe single step right away, or leaves a preview in
    /// ⌘T for the person to confirm with Return.
    func ask(_ text: String) async throws -> CommandResult {
        guard settings.naturalLanguageCommands else { throw CommandError.unavailable("Natural-language commands are off in Settings.") }
        guard OnDeviceModel.isAvailable else {
            throw CommandError.unavailable(OnDeviceModel.unavailableReason ?? "Apple Intelligence isn't available.")
        }
        let request = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !request.isEmpty else { throw CommandError.missingArgument("text") }
        let plan: CommandPlan
        do {
            plan = try await assistant.plan(request, context: askContext(for: request))
        } catch {
            // Esc or new typing already took the bar back. Otherwise say why, where it was asked.
            if case .thinking = assistant.phase {
                if commandBar != nil { assistant.fail(request, error) } else { assistant.cancel() }
            }
            throw error
        }
        if plan.needsPreview {
            if commandBar == nil { commandBar = CommandBarState(mode: .newTab, initialText: request) }
            assistant.show(plan)
            return CommandResult("Waiting for Return in the command bar to: \(describe(plan))")
        }
        assistant.cancel()
        commandBar = nil
        return try await runPlan(plan)
    }

    /// Return on the preview.
    func confirmAsk() {
        guard case .preview(let plan) = assistant.phase else { return }
        assistant.cancel()
        commandBar = nil
        Task {
            do { try await runPlan(plan) } catch {
                showToast(String(describing: error), symbol: "exclamationmark.triangle.fill")
            }
        }
    }

    /// Runs each step through `run(_:)`, as if typed one by one, then says what happened.
    @discardableResult
    func runPlan(_ plan: CommandPlan) async throws -> CommandResult {
        for step in plan.steps {
            try await run(step.invocation)
        }
        let text = doneMessage(for: plan)
        showToast(text, symbol: plan.closedTabCount != nil ? "xmark.circle.fill" : "sparkles")
        return CommandResult(text)
    }

    private func doneMessage(for plan: CommandPlan) -> String {
        guard let count = plan.closedTabCount else { return plan.summary.isEmpty ? String(localized: "Done") : plan.summary }
        let closed = count == 1 ? String(localized: "Closed 1 Tab") : String(localized: "Closed \(count) Tabs")
        guard let keys = shortcuts.chords(for: CommandInvocation(.tabsReopen)).first?.symbols else { return closed }
        return String(localized: "\(closed) · \(keys) Reopens")
    }

    private func describe(_ plan: CommandPlan) -> String {
        plan.steps.map { step in step.tab.map { "\(step.descriptor.title) \"\($0.displayTitle)\"" } ?? step.descriptor.title }
            .joined(separator: ", ")
    }

    private func askContext(for request: String) -> CommandAssistant.Context {
        let candidates = CommandIntent.candidates(for: request, in: commands)
        var table: [CommandID: [CommandChoice]] = [:]
        for descriptor in candidates where descriptor.choiceArgument != nil {
            table[descriptor.id] = commandChoices(for: descriptor)
        }
        let choices = table
        return CommandAssistant.Context(catalog: commands, candidates: candidates, tabs: tabs.tabs, current: tabs.selectedID,
                                        choices: { choices[$0.id] ?? [] })
    }
}

extension BrowserModel {
    static let askCommands = [
        CommandRunner([.commandBarAsk]) { model, invocation, _ in try await model.ask(invocation.string("text") ?? "") },
        CommandRunner([.settingsNaturalLanguage]) { model, invocation, _ in
            model.settings.naturalLanguageCommands = invocation.boolean("enabled") ?? !model.settings.naturalLanguageCommands
            return CommandResult(model.settings.naturalLanguageCommands ? "⌘T offers to do what a sentence asks." : "Natural-language commands are off.")
        },
    ]
}
