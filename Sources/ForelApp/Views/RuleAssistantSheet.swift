// Forel - A native macOS file-automation app
// Copyright (C) 2026  Lab421
//
// This program is free software: you can redistribute it and/or modify
// it under the terms of the GNU General Public License as published by
// the Free Software Foundation, either version 3 of the License, or
// (at your option) any later version.
//
// This program is distributed in the hope that it will be useful,
// but WITHOUT ANY WARRANTY; without even the implied warranty of
// MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
// GNU General Public License for more details.
//
// You should have received a copy of the GNU General Public License
// along with this program.  If not, see <https://www.gnu.org/licenses/>.

import SwiftUI
import ForelCore

/// What to open Ask AI on: writing a new rule from a description, or
/// explaining a rule in plain words.
struct RuleAssistantRequest: Identifiable {
    enum Tab: Hashable {
        case create
        case explain
    }

    let id = UUID()
    var tab: Tab
    /// The rule to explain, when opened from one.
    var rule: Rule?
}

/// "Explain…" in the rule editor's bottom bar: Ask AI on the draft.
/// Hidden until AI features are turned on in Settings → AI.
struct ExplainRuleButton: View {
    @EnvironmentObject var model: AppModel
    let rule: Rule
    @State private var showing = false

    var body: some View {
        if model.aiSettings.enabled {
            Button {
                showing = true
            } label: {
                Label("Explain…", systemImage: "text.bubble")
            }
            .buttonStyle(.bordered)
            .help("Have \(model.aiSettings.provider.label) explain this rule in plain words, step by step")
            .sheet(isPresented: $showing) {
                RuleAssistantSheet(
                    request: RuleAssistantRequest(tab: .explain, rule: rule),
                    folderPath: model.folders.first { $0.id == rule.folderId }?.path,
                    rules: [rule],
                    contextRules: model.rules.filter { $0.folderId == rule.folderId && $0.id != rule.id },
                    settings: model.aiSettings,
                    canCreate: false,
                    onAdd: { _ in },
                    onClose: { showing = false }
                )
            }
        }
    }
}

/// Ask AI, in two tabs. "Create a Rule": the user describes what should
/// happen in plain words, the AI writes the rule, Forel shows it as it will
/// read it (scope, conditions, actions) and the user can reply to have it
/// adjusted before it goes into the editor as a new, disabled rule.
/// "Explain a Rule": how Forel reads the rule, drawn at once without AI,
/// and the AI's plain-words walkthrough (when it runs, what it checks, what
/// it does, what to watch out for), with follow-up questions.
struct RuleAssistantSheet: View {
    let request: RuleAssistantRequest
    let folderPath: String?
    /// The rules that can be explained: the folder's rules, or the one draft
    /// the editor sends.
    let rules: [Rule]
    /// The other rules of the folder sent along for context; defaults to
    /// `rules` minus the one being explained.
    var contextRules: [Rule]? = nil
    let settings: AISettings
    /// Whether the Create tab is offered. It isn't when Ask AI opens from
    /// the rule editor: a rule written there could not be added anywhere.
    var canCreate = true
    /// The rule the AI wrote, to add to the folder. It opens in the editor
    /// as a new rule, disabled.
    let onAdd: (Rule) -> Void
    let onClose: () -> Void
    @EnvironmentObject private var model: AppModel

    private enum Phase { case writing, explaining, replying }

    @State private var tab: RuleAssistantRequest.Tab = .create
    @State private var description = ""
    @State private var draft: RuleEdit?
    @State private var draftConversation: RuleReviewConversation?
    @State private var selectedRuleId: String?
    @State private var walkthrough: RuleWalkthrough?
    @State private var walkthroughConversation: RuleReviewConversation?
    @State private var replyText = ""
    @State private var lastReply: String?
    @State private var error: String?
    @State private var phase: Phase?
    @State private var task: Task<Void, Never>?

    private var selectedRule: Rule? {
        rules.first { $0.id == selectedRuleId } ?? rules.first
    }

    /// The rule the next request is about: the draft or the selected rule.
    private var subject: Rule? {
        tab == .create ? draft?.rule : selectedRule
    }

    private var conversation: RuleReviewConversation? {
        tab == .create ? draftConversation : walkthroughConversation
    }

    private var canReply: Bool {
        phase == nil && conversation != nil && subject != nil
    }

    private var folderId: String? {
        request.rule?.folderId ?? rules.first?.folderId ?? model.selectedFolderId
    }

    /// The other rules of the folder, sent along so the service writes a
    /// rule that fits the ones already there and doesn't repeat one.
    private var otherRules: [Rule] {
        contextRules ?? rules.filter { $0.id != subject?.id }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ViewHeader(
                title: "Ask AI",
                subtitle: String(localized: "\(settings.provider.label) writes a rule from your description, or explains one in plain words"),
                systemImage: "sparkles"
            )

            if canCreate {
                Picker("Ask AI", selection: $tab) {
                    Text("Create a Rule").tag(RuleAssistantRequest.Tab.create)
                    Text("Explain a Rule").tag(RuleAssistantRequest.Tab.explain)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(maxWidth: 320)
                .disabled(phase != nil)
            }

            if let error { errorText(error) }

            if let phase {
                progress(phase)
            } else if tab == .create {
                createPane
            } else {
                explainPane
            }

            if canReply {
                replyField
            }

            Text(privacyText)
                .font(.caption)
                .foregroundStyle(Color.secondary)
                .fixedSize(horizontal: false, vertical: true)

            if let estimate = requestSizeEstimate {
                Label(estimate, systemImage: "arrow.up.forward.circle")
                    .font(.caption)
                    .foregroundStyle(Color.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Divider().overlay(ForelTheme.divider)

            HStack {
                if phase != nil {
                    Button("Stop") {
                        task?.cancel()
                        task = nil
                        phase = nil
                    }
                    .buttonStyle(.bordered)
                } else if tab == .create, draft != nil {
                    Button("Start Over") {
                        self.draft = nil
                        draftConversation = nil
                        lastReply = nil
                        error = nil
                    }
                    .buttonStyle(.bordered)
                    .help("Describe the rule again, from a blank page")
                }
                Spacer()
                if phase == nil {
                    Button("Close", action: onClose)
                        .buttonStyle(.bordered)
                        .keyboardShortcut(.cancelAction)
                    if tab == .create {
                        if let draft {
                            Button("Add to This Folder") {
                                onAdd(draft.rule)
                            }
                            .buttonStyle(.borderedProminent)
                            .help("Open the rule in the editor, where you check it, use Test and save it. It starts disabled.")
                        } else {
                            Button("Create Rule", action: writeRule)
                                .buttonStyle(.borderedProminent)
                                .keyboardShortcut(.defaultAction)
                                .disabled(description.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || folderId == nil)
                                .help("\(settings.provider.label) writes the rule and shows it here before anything is added")
                        }
                    } else if walkthrough == nil {
                        Button("Explain with AI", action: explainRule)
                            .buttonStyle(.borderedProminent)
                            .keyboardShortcut(.defaultAction)
                            .disabled(selectedRule == nil)
                            .help("\(settings.provider.label) explains the selected rule in plain words")
                    } else {
                        Button("Explain Again", action: explainRule)
                            .buttonStyle(.bordered)
                            .disabled(selectedRule == nil)
                            .help("\(settings.provider.label) explains the rule again from the start")
                    }
                }
            }
        }
        .padding(22)
        .frame(width: 720, height: 700)
        .background(ForelTheme.background)
        .onAppear {
            tab = request.tab
            selectedRuleId = request.rule?.id ?? rules.first?.id
        }
        .onDisappear { task?.cancel() }
    }

    // MARK: Create

    @ViewBuilder private var createPane: some View {
        if let draft {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if let lastReply { youSaid(lastReply) }
                    if let explanation = draft.explanation, !explanation.isEmpty {
                        Text(explanation)
                            .font(.callout)
                            .foregroundStyle(Color.primary)
                            .fixedSize(horizontal: false, vertical: true)
                            .textSelection(.enabled)
                    }
                    SectionLabel(title: "The rule as Forel will run it")
                    ForelCard {
                        VStack(alignment: .leading, spacing: 10) {
                            RuleSummaryHeader(rule: draft.rule, folderPath: folderPath, showsState: true)
                            Divider().overlay(ForelTheme.divider)
                            RuleDetails(rule: draft.rule)
                                .padding(.horizontal, 14)
                                .padding(.bottom, 12)
                        }
                        .padding(.top, 12)
                    }
                    Text("Check it, then Add to This Folder: the rule opens in the editor, disabled, where you can use Test and turn it on.")
                        .font(.subheadline)
                        .foregroundStyle(Color.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.trailing, 6)
            }
            .frame(maxHeight: .infinity)
        } else {
            VStack(alignment: .leading, spacing: 8) {
                Text("What should the new rule do?")
                    .font(.headline)
                    .foregroundStyle(Color.primary)
                Text("Describe it as you would to a person. \(settings.provider.label) writes the rule from what Forel can do, and shows it here before anything is added.")
                    .font(.subheadline)
                    .foregroundStyle(Color.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                TextField("e.g. “Put the screenshots I take with CleanShot in a Screenshots folder, in subfolders by year, month and day”", text: $description, axis: .vertical)
                    .lineLimit(4...8)
                    .textFieldStyle(.roundedBorder)
                if let folderPath {
                    Label {
                        Text("Added to: \(folderPath)").textSelection(.enabled)
                    } icon: {
                        Image(systemName: "folder")
                    }
                    .font(.subheadline)
                    .foregroundStyle(Color.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            .frame(maxHeight: .infinity, alignment: .top)
        }
    }

    // MARK: Explain

    @ViewBuilder private var explainPane: some View {
        if rules.isEmpty {
            ContentUnavailableView {
                Label("No rule to explain", systemImage: "text.bubble")
            } description: {
                Text("Select a rule in the list, then choose Explain with AI.")
            }
        } else {
            VStack(alignment: .leading, spacing: 10) {
                if rules.count > 1 {
                    Picker("Rule", selection: $selectedRuleId) {
                        ForEach(rules) { rule in
                            Text(rule.name).tag(Optional(rule.id))
                        }
                    }
                    .onChange(of: selectedRuleId) { _, _ in
                        walkthrough = nil
                        walkthroughConversation = nil
                        lastReply = nil
                        error = nil
                    }
                }
                if let selectedRule {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 12) {
                            if let lastReply { youSaid(lastReply) }
                            if let walkthrough {
                                RuleWalkthroughView(walkthrough: walkthrough)
                            }
                            SectionLabel(title: walkthrough == nil ? "How Forel reads it" : "The rule as it is set up")
                            ForelCard {
                                VStack(alignment: .leading, spacing: 10) {
                                    RuleSummaryHeader(rule: selectedRule, folderPath: folderPath, showsState: true)
                                    Divider().overlay(ForelTheme.divider)
                                    RuleDetails(rule: selectedRule)
                                        .padding(.horizontal, 14)
                                        .padding(.bottom, 12)
                                }
                                .padding(.top, 12)
                            }
                        }
                        .padding(.trailing, 6)
                    }
                    .frame(maxHeight: .infinity)
                }
            }
        }
    }

    // MARK: Shared pieces

    @ViewBuilder private func progress(_ phase: Phase) -> some View {
        VStack(spacing: 8) {
            ProgressView().controlSize(.small)
            Text(progressText(phase))
                .font(.callout)
                .foregroundStyle(Color.primary)
            Text("This can take up to a minute.")
                .font(.subheadline)
                .foregroundStyle(Color.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func progressText(_ phase: Phase) -> String {
        switch phase {
        case .writing: return String(localized: "\(settings.provider.label) is writing the rule…")
        case .explaining: return String(localized: "\(settings.provider.label) is reading the rule…")
        case .replying: return String(localized: "\(settings.provider.label) is considering your reply…")
        }
    }

    private func errorText(_ message: String) -> some View {
        Label {
            Text(message)
        } icon: {
            Image(systemName: "exclamationmark.circle")
        }
        .font(.subheadline)
        .foregroundStyle(ForelTheme.danger)
        .fixedSize(horizontal: false, vertical: true)
        .textSelection(.enabled)
    }

    private func youSaid(_ text: String) -> some View {
        Label {
            Text(text).textSelection(.enabled)
        } icon: {
            Image(systemName: "person.crop.circle")
        }
        .font(.subheadline)
        .foregroundStyle(Color.secondary)
        .fixedSize(horizontal: false, vertical: true)
    }

    private var replyField: some View {
        HStack(alignment: .bottom, spacing: 8) {
            TextField(
                tab == .create
                    ? "Reply to the AI: ask for a change, e.g. “only PNG files” or “also add a tag”…"
                    : "Ask about this rule, e.g. “what happens to files that are already there?”…",
                text: $replyText,
                axis: .vertical
            )
            .lineLimit(1...4)
            .textFieldStyle(.roundedBorder)
            .onSubmit(sendReply)
            Button("Send", action: sendReply)
                .disabled(replyText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .help(tab == .create
                      ? "The AI adjusts the rule it wrote, or keeps it and answers you"
                      : "The AI answers in plain words")
        }
    }

    private var privacyText: LocalizedStringKey {
        tab == .create
            ? "Sends what you write, the watched folder's path and the folder's other rules (conditions, actions and folder paths) to \(RuleReviewer.serviceHost(settings)) — never the names or contents of your files."
            : "Sends the rule (conditions, actions, folder paths and scripts, without upload passwords), the watched folder's path and its other rules to \(RuleReviewer.serviceHost(settings)) — never the names or contents of your files."
    }

    /// Where the next request goes and about how big it is, so it's clear
    /// what leaves the Mac and what the service bills before pressing.
    private var requestSizeEstimate: String? {
        guard let folderId else { return nil }
        let next: RuleReviewConversation?
        if let conversation {
            next = conversation
        } else if tab == .create {
            next = try? RuleReviewer.authorConversation(request: description, folderPath: folderPath, otherRules: otherRules)
        } else {
            next = selectedRule.flatMap { try? RuleReviewer.explainConversation(rule: $0, folderPath: folderPath, otherRules: otherRules) }
        }
        guard let next else { return nil }
        let tokens = next.estimatedTokens
        return String(localized: "Goes to \(RuleReviewer.serviceHost(settings)) (\(settings.model)): about \(tokens.formatted()) tokens per request, billed by your AI service.")
    }

    // MARK: Actions

    private func writeRule() {
        guard phase == nil, let folderId else { return }
        let text = description.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        error = nil
        lastReply = nil
        phase = .writing
        let apiKey = AIKeychain.key(for: settings.provider.rawValue)
        let folderPath = folderPath, settings = settings, otherRules = otherRules
        task = Task {
            do {
                let (result, conversation) = try await RuleReviewer.author(
                    request: text, folderId: folderId, folderPath: folderPath, otherRules: otherRules,
                    settings: settings, apiKey: apiKey
                )
                guard !Task.isCancelled else { return }
                draft = result
                draftConversation = conversation
            } catch {
                report(error)
            }
            if !Task.isCancelled { phase = nil; task = nil }
        }
    }

    private func explainRule() {
        guard phase == nil, let rule = selectedRule else { return }
        error = nil
        lastReply = nil
        phase = .explaining
        let apiKey = AIKeychain.key(for: settings.provider.rawValue)
        let folderPath = folderPath, settings = settings
        let others = otherRules
        task = Task {
            do {
                let (result, conversation) = try await RuleReviewer.explain(
                    rule: rule, folderPath: folderPath, otherRules: others,
                    settings: settings, apiKey: apiKey
                )
                guard !Task.isCancelled else { return }
                walkthrough = result
                walkthroughConversation = conversation
            } catch {
                report(error)
            }
            if !Task.isCancelled { phase = nil; task = nil }
        }
    }

    private func sendReply() {
        let feedback = replyText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard canReply, !feedback.isEmpty, let conversation, let subject else { return }
        error = nil
        phase = .replying
        let apiKey = AIKeychain.key(for: settings.provider.rawValue)
        let settings = settings
        task = Task {
            do {
                let (reply, next) = try await RuleReviewer.reply(
                    feedback, to: conversation, rule: subject, settings: settings, apiKey: apiKey
                )
                guard !Task.isCancelled else { return }
                switch reply {
                case .edit(let result):
                    guard tab == .create else { break }
                    draft = result
                    draftConversation = next
                case .explain(let result):
                    walkthrough = result
                    walkthroughConversation = next
                case .review:
                    break
                }
                lastReply = feedback
                replyText = ""
            } catch {
                report(error)
            }
            if !Task.isCancelled { phase = nil; task = nil }
        }
    }

    private func report(_ failure: Error) {
        guard !Task.isCancelled, !(failure is CancellationError) else { return }
        switch failure {
        case let failure as ScriptGenerationError: error = failure.message
        case let failure as RuleEditError: error = failure.description
        default: error = failure.localizedDescription
        }
    }
}

/// The rule's name and state above its details, with where it watches.
struct RuleSummaryHeader: View {
    let rule: Rule
    let folderPath: String?
    var showsState = false

    private var scopeText: String {
        switch rule.recursionDepth {
        case nil: return String(localized: "This folder and all subfolders")
        case 0?: return String(localized: "This folder only")
        case let depth?: return String(localized: "\(depth) level\(depth == 1 ? "" : "s") of subfolders")
        }
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: "folder.badge.gearshape")
                .foregroundStyle(ForelTheme.accent)
            VStack(alignment: .leading, spacing: 2) {
                Text(rule.name.isEmpty ? String(localized: "Untitled Rule") : rule.name)
                    .font(.headline)
                    .foregroundStyle(Color.primary)
                    .textSelection(.enabled)
                if let folderPath {
                    Text("\(folderPath) · \(scopeText)")
                        .font(.caption)
                        .foregroundStyle(Color.secondary)
                        .lineLimit(2)
                        .truncationMode(.middle)
                        .textSelection(.enabled)
                } else {
                    Text(scopeText)
                        .font(.caption)
                        .foregroundStyle(Color.secondary)
                }
            }
            Spacer()
            if showsState {
                Text(localized(rule.enabled ? "Enabled" : "Disabled"))
                    .font(.caption.weight(.semibold))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Capsule().fill((rule.enabled ? ForelTheme.success : Color.secondary).opacity(0.15)))
                    .foregroundStyle(rule.enabled ? ForelTheme.success : Color.secondary)
            }
        }
        .padding(.horizontal, 14)
    }
}

/// The AI's walkthrough drawn as a flow: when the rule runs, what it checks,
/// what it does, one step at a time, and what to watch out for.
struct RuleWalkthroughView: View {
    let walkthrough: RuleWalkthrough

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if !walkthrough.headline.isEmpty {
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: "sparkles")
                        .foregroundStyle(ForelTheme.accent)
                        .padding(.top, 2)
                    Text(walkthrough.headline)
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(Color.primary)
                        .fixedSize(horizontal: false, vertical: true)
                        .textSelection(.enabled)
                }
            }

            if let when = walkthrough.when {
                flowRow(icon: "folder", color: .blue, title: "When", isLast: walkthrough.checks.isEmpty && walkthrough.does.isEmpty) {
                    Text(when)
                        .font(.callout)
                        .foregroundStyle(Color.primary)
                        .fixedSize(horizontal: false, vertical: true)
                        .textSelection(.enabled)
                }
            }

            flowRow(
                icon: "line.3.horizontal.decrease.circle", color: .purple, title: "If",
                isLast: walkthrough.does.isEmpty
            ) {
                if walkthrough.checks.isEmpty {
                    Text("Every file in this folder.")
                        .font(.callout)
                        .foregroundStyle(Color.primary)
                } else {
                    ForEach(walkthrough.checks) { step in
                        stepRow(step, badge: .checkmark)
                    }
                }
            }

            flowRow(icon: "bolt.fill", color: .orange, title: "Then", isLast: walkthrough.watchOut.isEmpty) {
                if walkthrough.does.isEmpty {
                    Text("Nothing: the rule has no actions.")
                        .font(.callout)
                        .foregroundStyle(Color.primary)
                } else {
                    ForEach(Array(walkthrough.does.enumerated()), id: \.element.id) { index, step in
                        stepRow(step, badge: .number(index + 1))
                    }
                }
            }

            if !walkthrough.watchOut.isEmpty {
                ForelCard {
                    VStack(alignment: .leading, spacing: 8) {
                        Label("Watch out", systemImage: "exclamationmark.triangle")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.orange)
                        ForEach(walkthrough.watchOut, id: \.self) { risk in
                            Text(risk)
                                .font(.callout)
                                .foregroundStyle(Color.primary)
                                .fixedSize(horizontal: false, vertical: true)
                                .textSelection(.enabled)
                        }
                    }
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
        .padding(.bottom, 4)
    }

    private enum Badge {
        case checkmark
        case number(Int)
    }

    /// A stage of the flow: an icon on a vertical line, the stage's title,
    /// and its steps beside it.
    private func flowRow<Content: View>(
        icon: String, color: Color, title: LocalizedStringKey, isLast: Bool,
        @ViewBuilder content: () -> Content
    ) -> some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(spacing: 0) {
                Image(systemName: icon)
                    .font(.callout.weight(.semibold))
                    .foregroundStyle(color)
                    .frame(width: 28, height: 28)
                    .background(Circle().fill(color.opacity(0.14)))
                if !isLast {
                    Rectangle()
                        .fill(color.opacity(0.25))
                        .frame(width: 2)
                        .frame(maxHeight: .infinity)
                }
            }
            VStack(alignment: .leading, spacing: 8) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.secondary)
                    .padding(.top, 5)
                content()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func stepRow(_ step: RuleWalkthrough.Step, badge: Badge) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Group {
                switch badge {
                case .checkmark: Image(systemName: "checkmark").font(.caption.weight(.bold))
                case .number(let n): Text("\(n)").font(.caption.weight(.bold))
                }
            }
            .foregroundStyle(ForelTheme.accent)
            .frame(width: 18, height: 18)
            .background(Circle().fill(ForelTheme.accent.opacity(0.15)))
            VStack(alignment: .leading, spacing: 2) {
                Text(step.title)
                    .font(.callout.weight(.medium))
                    .foregroundStyle(Color.primary)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
                if !step.detail.isEmpty {
                    Text(step.detail)
                        .font(.subheadline)
                        .foregroundStyle(Color.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .textSelection(.enabled)
                }
            }
        }
        .accessibilityElement(children: .combine)
    }
}
