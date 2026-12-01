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
import AppKit
import UniformTypeIdentifiers
import ForelCore
struct RuleListView: View {
    @EnvironmentObject var model: AppModel
    @State private var editingRule: Rule?
    /// Ask AI (write or explain a rule), when open.
    @State private var assistantRequest: RuleAssistantRequest?
    /// Set when the editor opens on a rule Review with AI rewrote from the
    /// rule list's context menu.
    @State private var editingAIEdit: AIEditState?
    @State private var reviewingRule: Rule?
    @State private var organizingSheet: RuleOrganizingSheet?
    @State private var searchText = ""
    @State private var isConfirmingDelete = false
    @AppStorage("ruleShowsInspector") private var showsInspector = true

    private var selectedFolder: WatchedFolder? {
        model.folders.first { $0.id == model.selectedFolderId }
    }

    private var otherFolders: [WatchedFolder] {
        model.folders.filter { $0.id != model.selectedFolderId }
    }

    /// Filtering looks inside conditions and actions too, not only names.
    private var visibleRules: [Rule] {
        RuleSearch.filter(model.rules, query: searchText)
    }

    /// For rules found by a condition or action rather than their name,
    /// what matched — so it's clear why the rule is in the filtered list.
    private var matchHints: [String: String] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return [:] }
        var hints: [String: String] = [:]
        for rule in model.rules {
            guard let match = RuleSearch.match(rule, query: query), match.field != .name else { continue }
            hints[rule.id] = "\(match.field == .condition ? "If" : "Then") \(match.text)"
        }
        return hints
    }

    /// Order numbers stay stable (position in the full list) while filtering.
    private var orderById: [String: Int] {
        Dictionary(model.rules.enumerated().map { ($1.id, $0 + 1) }, uniquingKeysWith: { a, _ in a })
    }

    private var hasNotices: Bool {
        model.paused || selectedFolder?.enabled == false || model.runNowMessageForSelectedFolder != nil
    }

    var body: some View {
        GeometryReader { proxy in
            content
                .inspector(isPresented: $showsInspector) {
                    RuleInspector(rules: model.rules) { rule in
                        editingRule = rule
                    }
                }
                .sheet(item: $editingRule, onDismiss: { editingAIEdit = nil }) { rule in
                    RuleEditorView(
                        rule: rule,
                        linkedFolderIds: model.linkedFolderIds(for: rule),
                        aiEdit: editingAIEdit,
                        preferredHeight: editorHeight(for: proxy.size.height)
                    ) { saved, destinations, unlink in
                        try model.saveRule(saved, sharingWith: destinations, unlink: unlink)
                    } onClose: {
                        editingRule = nil
                    }
                }
                .sheet(item: $reviewingRule) { rule in
                    RuleReviewSheet(
                        rule: rule,
                        folderPath: model.folders.first { $0.id == rule.folderId }?.path,
                        otherRules: model.rules.filter { $0.folderId == rule.folderId && $0.id != rule.id },
                        settings: model.aiSettings,
                        onEdited: { edit, count, reviewId in
                            // The rewritten rule opens in the editor, where
                            // it is checked and saved like any other change.
                            editingAIEdit = AIEditState(previous: rule, edit: edit, count: count, reviewId: reviewId)
                            reviewingRule = nil
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                                editingRule = edit.rule
                            }
                        },
                        onClose: { reviewingRule = nil }
                    )
                }
                .sheet(item: $assistantRequest) { request in
                    RuleAssistantSheet(
                        request: request,
                        folderPath: model.folders.first { $0.id == model.selectedFolderId }?.path,
                        rules: model.rules,
                        settings: model.aiSettings,
                        onAdd: { rule in
                            // The new rule opens in the editor, like one made
                            // with New Rule, once this sheet is gone.
                            assistantRequest = nil
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                                model.pendingNewRule = rule
                            }
                        },
                        onClose: { assistantRequest = nil }
                    )
                }
                .sheet(item: $model.previewResult) { result in
                    PreviewSheet(result: result, disabledRuleCount: model.rules.filter { !$0.enabled }.count) { model.previewResult = nil }
                }
                .onChange(of: model.requestedOrganizingSheet) { _, requested in
                    guard let requested else { return }
                    model.requestedOrganizingSheet = nil
                    if organizingSheet == nil { organizingSheet = requested } else { switchSheet(to: requested) }
                }
                .sheet(item: $organizingSheet) { sheet in
                    switch sheet {
                    case .check:
                        RuleCheckSheet(
                            onSuggestOrder: { switchSheet(to: .order) },
                            onDailyInbox: { switchSheet(to: .dailyInbox) },
                            onClose: { organizingSheet = nil }
                        )
                    case .order:
                        SuggestOrderSheet { organizingSheet = nil }
                    case .dailyInbox:
                        DailyInboxSheet { organizingSheet = nil }
                    case .flow:
                        FolderFlowSheet { organizingSheet = nil }
                    }
                }
                .toolbar {
                    ToolbarItemGroup(placement: .primaryAction) {
                        Button {
                            model.startNewRule()
                        } label: {
                            Label("New Rule", systemImage: "plus")
                        }
                        .help("New Rule (⌘N)")
                        .disabled(model.selectedFolderId == nil)

                        if model.aiSettings.enabled {
                            Button {
                                assistantRequest = RuleAssistantRequest(tab: .create)
                            } label: {
                                Label("Ask AI…", systemImage: "sparkles")
                            }
                            .help("Describe a rule in plain words and the AI writes it, or have the AI explain a rule in plain words")
                            .disabled(model.selectedFolderId == nil)
                        }

                        runNowControl

                        Button {
                            model.preview()
                        } label: {
                            if model.isPreviewing {
                                HStack(spacing: 6) {
                                    ProgressView().controlSize(.small)
                                    Text("Scanning…")
                                }
                            } else {
                                Label("Preview (Dry Run)", systemImage: "eye")
                            }
                        }
                        .disabled(model.selectedFolderId == nil || model.isPreviewing)

                        organizeMenu
                        importExportMenu
                        issuesButton
                        selectionMenu
                        deleteButton
                        inspectorToggle
                    }
                }
                .searchable(
                    text: $searchText,
                    placement: .toolbar,
                    prompt: "Filter rules"
                )
                .onReceive(model.$pendingNewRule) { rule in
                    guard let rule else { return }
                    model.pendingNewRule = nil
                    editingRule = rule
                }
                .onReceive(model.$pendingEditRule) { rule in
                    guard let rule else { return }
                    model.pendingEditRule = nil
                    editingRule = rule
                }
                .onReceive(model.$revealedRuleId) { ruleId in
                    guard let ruleId else { return }
                    model.revealedRuleId = nil
                    reveal(ruleId)
                }
                .animation(.easeInOut(duration: 0.25), value: model.runNowMessageForSelectedFolder)
                .confirmationDialog(
                    "Delete \(model.selectedRuleIds.count) rule\(model.selectedRuleIds.count == 1 ? "" : "s")?",
                    isPresented: $isConfirmingDelete,
                    titleVisibility: .visible
                ) {
                    Button("Delete \(model.selectedRuleIds.count) Rule\(model.selectedRuleIds.count == 1 ? "" : "s")", role: .destructive) {
                        model.deleteRules(model.selectedRules)
                    }
                    Button("Cancel", role: .cancel) {}
                } message: {
                    Text("The rules are removed from this folder. Their past activity stays in Activity.")
                }
        }
    }

    private var content: some View {
        VStack(spacing: 0) {
            if model.selectedFolderId != nil, hasNotices {
                VStack(alignment: .leading, spacing: 10) {
                    if model.paused {
                        pausedBanner
                    }
                    if let folder = selectedFolder, !folder.enabled {
                        folderOffBanner(folder)
                    }
                    if let runNowMessage = model.runNowMessageForSelectedFolder {
                        runNowBanner(runNowMessage)
                            .transition(.opacity.combined(with: .move(edge: .top)))
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
            }

            if model.rules.isEmpty {
                emptyState
            } else if visibleRules.isEmpty {
                ContentUnavailableView.search(text: searchText)
            } else {
                RuleTableView(
                    rules: visibleRules,
                    orderById: orderById,
                    matchHints: matchHints,
                    otherFolders: otherFolders,
                    onEdit: { editingRule = $0 },
                    onReview: { reviewingRule = $0 },
                    onExplain: { assistantRequest = RuleAssistantRequest(tab: .explain, rule: $0) },
                    onDelete: { targets in
                        model.selectedRuleIds = Set(targets.map(\.id))
                        isConfirmingDelete = true
                    }
                )
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .frame(minWidth: 460)
        .background(ForelTheme.background)
    }

    /// Brings a rule picked in the rule palette into view: selected in the
    /// table, with the inspector open on it.
    private func reveal(_ ruleId: String) {
        guard model.rules.contains(where: { $0.id == ruleId }) else { return }
        if !visibleRules.contains(where: { $0.id == ruleId }) {
            searchText = ""
        }
        model.selectedRuleIds = [ruleId]
        showsInspector = true
    }

    private func editorHeight(for availableHeight: CGFloat) -> CGFloat {
        max(680, availableHeight - 64)
    }

    @ViewBuilder
    private func runNowBanner(_ message: AppModel.RunNowMessage) -> some View {
        let tint = message.hasFailures ? Color.orange : ForelTheme.success
        HStack(spacing: 6) {
            Image(systemName: message.hasFailures ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
            Text(message.text)
            if message.hasFailures {
                Button {
                    model.dismissRunNowMessage()
                    model.showActivity(forFolder: message.folderId)
                } label: {
                    Text("Show in Activity").underline()
                }
                .buttonStyle(.plain)
                .padding(.leading, 4)
                Button {
                    model.dismissRunNowMessage()
                } label: {
                    Image(systemName: "xmark")
                        .font(.caption.weight(.semibold))
                }
                .buttonStyle(.plain)
                .help("Dismiss")
            }
        }
        .font(.callout.weight(.medium))
        .foregroundStyle(tint)
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .background(Capsule().fill(tint.opacity(0.14)))
    }

    // MARK: - Window toolbar

    /// Run Now turns into its own progress and a Stop while it runs.
    @ViewBuilder
    private var runNowControl: some View {
        if model.isRunningNow {
            HStack(spacing: 6) {
                if let total = model.runNowProgress?.total, total > 0 {
                    ProgressView(value: Double(model.runNowProgress?.done ?? 0), total: Double(total))
                        .frame(width: 80)
                    Text("\(model.runNowProgress?.done ?? 0) of \(total)")
                        .font(.subheadline.monospacedDigit())
                        .foregroundStyle(Color.secondary)
                } else {
                    ProgressView().controlSize(.small)
                    Text("Running…")
                }
                Button("Stop") { model.stopRunNow() }
                    .help("Stops after the current file. What was already done stays done and can be undone in Activity.")
            }
        } else {
            Button {
                model.runNow()
            } label: {
                Label("Run Now", systemImage: "play.fill")
            }
            .disabled(model.selectedFolderId == nil)
        }
    }

    private var organizeMenu: some View {
        Menu {
            Button("Check Rules…") { organizingSheet = .check }
            Button("Suggest Order…") { organizingSheet = .order }
                .disabled(model.rules.count < 2)
            Button("Coming Up in the Next 24 Hours…") { model.previewUpcoming() }
                .disabled(!model.selectedFolderHasTimedRules || model.isPreviewing)
                .help("Shows what rules that wait (such as \"Date Added is older than 1 day\") will do here within a day, without changing anything")
            Divider()
            Button("Set Up Daily Inbox…") { organizingSheet = .dailyInbox }
            Button("Folder Flow…") { organizingSheet = .flow }
        } label: {
            Label("Organize", systemImage: "list.bullet.indent")
        }
        .disabled(model.selectedFolderId == nil)
    }

    private var importExportMenu: some View {
        Menu {
            Button("Import Rules…", action: importRules)
            Button("Export Rules…", action: exportRules)
                .disabled(model.rules.isEmpty)
        } label: {
            Label("Import / Export", systemImage: "arrow.left.arrow.right")
        }
        .disabled(model.selectedFolderId == nil)
    }

    /// Rules that get in each other's way; opens Check Rules. Shown with
    /// its count because "how many" is the useful part.
    @ViewBuilder
    private var issuesButton: some View {
        let warnings = model.selectedFolderDiagnostics.filter { $0.severity == .warning }.count
        if warnings > 0 {
            Button {
                organizingSheet = .check
            } label: {
                Label("\(warnings) rule issue\(warnings == 1 ? "" : "s")", systemImage: "exclamationmark.triangle.fill")
            }
            .labelStyle(.titleAndIcon)
            .tint(.orange)
            .help("Some rules in this folder get in each other's way. Click to see what to change.")
        }
    }

    /// Closes one organizing sheet and opens another once it's gone.
    private func switchSheet(to sheet: RuleOrganizingSheet) {
        organizingSheet = nil
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
            organizingSheet = sheet
        }
    }

    private func importRules() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.allowedContentTypes = [
            UTType(filenameExtension: "forelrules") ?? .json,
            UTType(filenameExtension: "hazelrules") ?? .data,
        ]
        panel.prompt = "Import"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        model.importRules(from: url)
    }

    private func exportRules() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [UTType(filenameExtension: "forelrules") ?? .json]
        // Rules are exported per watched folder; naming the file after it keeps
        // exports of different folders from all proposing the same filename.
        let folderName = selectedFolder.map { ($0.path as NSString).lastPathComponent } ?? ""
        panel.nameFieldStringValue = folderName.isEmpty ? "Forel Rules.forelrules" : "Forel Rules - \(folderName).forelrules"
        panel.prompt = "Export"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        model.exportRules(to: url)
    }

    private var pausedBanner: some View {
        noticeBanner(
            icon: "pause.circle.fill",
            title: "Automatic watching is paused",
            message: "Rules only run when you choose Run Now.",
            action: (title: "Resume Watching", handler: model.togglePaused)
        )
    }

    /// A folder with watching off looks like any other in the list, so the
    /// one in front of the user says so — and offers the switch.
    private func folderOffBanner(_ folder: WatchedFolder) -> some View {
        noticeBanner(
            icon: "folder",
            title: "Watching is off for this folder",
            message: "Rules here only run when you choose Run Now.",
            action: (title: "Turn On", handler: { model.toggleFolder(folder, enabled: true) })
        )
    }

    private func noticeBanner(
        icon: String,
        title: LocalizedStringKey,
        message: LocalizedStringKey,
        action: (title: LocalizedStringKey, handler: () -> Void)
    ) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.title3.weight(.semibold))
                .foregroundStyle(.orange)

            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.callout.weight(.semibold))
                    .foregroundStyle(Color.primary)
                Text(message)
                    .font(.caption)
                    .foregroundStyle(Color.secondary)
            }

            Spacer(minLength: 8)

            Button(action.title, action: action.handler)
                .buttonStyle(.bordered)
        }
        .padding(.vertical, 9)
        .padding(.horizontal, 12)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color.orange.opacity(0.10))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Color.orange.opacity(0.30))
        )
    }

    /// What the rules can be made to do together. Enable and Disable act on
    /// the selection; Enable All / Disable All act on every rule in the
    /// folder, with or without a selection. Each row's checkbox is one click
    /// for a single rule.
    private var selectionMenu: some View {
        let selected = model.selectedRules
        let all = model.rules
        return Menu {
            Button("Enable") { model.setRulesEnabled(selected, true) }
                .disabled(!selected.contains { !$0.enabled })
            Button("Disable") { model.setRulesEnabled(selected, false) }
                .disabled(!selected.contains { $0.enabled })
            Divider()
            Button("Enable All") { model.setRulesEnabled(all, true) }
                .disabled(!all.contains { !$0.enabled })
            Button("Disable All") { model.setRulesEnabled(all, false) }
                .disabled(!all.contains { $0.enabled })
            Divider()
            Button("Duplicate") { selected.forEach { model.duplicateRule($0) } }
                .disabled(selected.isEmpty)
        } label: {
            Label("Actions", systemImage: "ellipsis.circle")
        }
        .disabled(all.isEmpty)
        .help("Change the selected rules together, or every rule in this folder")
    }

    /// Deleting is destructive, so it keeps a confirmation and stays out
    /// of the Actions menu.
    private var deleteButton: some View {
        Button(role: .destructive) {
            isConfirmingDelete = true
        } label: {
            Label("Delete", systemImage: "trash")
        }
        .keyboardShortcut(.delete, modifiers: .command)
        .disabled(model.selectedRuleIds.isEmpty)
        .help("Delete the selected rules (⌘⌫)")
    }

    private var inspectorToggle: some View {
        Button {
            showsInspector.toggle()
        } label: {
            Label("Inspector", systemImage: "sidebar.right")
        }
        .keyboardShortcut("i", modifiers: [.command, .option])
        .help("Show or hide the inspector (⌥⌘I)")
    }

    private var emptyState: some View {
        ContentUnavailableView {
            Label("No rules yet", systemImage: "list.bullet.rectangle")
        } description: {
            Text("Create a rule to automate files in this folder.")
        } actions: {
            Button("New Rule") { model.startNewRule() }
                .buttonStyle(.borderedProminent)
            Menu {
                ForEach(RuleTemplate.allCases) { template in
                    Button {
                        guard let folderId = model.selectedFolderId else { return }
                        var rule = template.rule(folderId: folderId)
                        rule.name = localized(template.title)
                        editingRule = rule
                    } label: {
                        Label(localized(template.title), systemImage: template.systemImage)
                    }
                }
            } label: {
                Text("Start from a Template")
            }
            .help("Opens a ready-made rule in the editor. Nothing runs until you save it and turn it on.")
        }
    }
}

struct RuleDetails: View {
    let rule: Rule

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            detailSection(
                label: "IF",
                rows: conditionRows,
                emptyText: "Matches every file in scope."
            )

            detailSection(
                label: "DO",
                rows: actionRows,
                emptyText: "No actions configured."
            )
        }
        .textSelection(.enabled)
    }

    private var conditionRows: [RuleDetailRow] {
        rule.conditions.map { condition in
            RuleDetailRow(
                icon: condition.kind.iconSystemName,
                badge: condition.kind.label,
                title: "\(condition.operator.label) \(conditionValueLabel(condition))\(condition.caseInsensitive ? " (\(localized("ignoring case")))" : "")",
                detail: nil
            )
        }
    }

    private func conditionValueLabel(_ condition: Condition) -> String {
        switch condition.kind {
        case .duplicate: return DuplicateScope(rawValue: condition.value)?.label ?? condition.value
        case .dayOfWeek: return WeekdayValue(rawValue: condition.value)?.label ?? condition.value
        case .powerSource: return PowerSourceValue(rawValue: condition.value)?.label ?? condition.value
        default: return condition.value
        }
    }

    private var actionRows: [RuleDetailRow] {
        rule.actions.sorted { $0.position < $1.position }.map { action in
            let summary = actionSummary(action)
            return RuleDetailRow(
                icon: action.kind.iconSystemName,
                badge: action.kind.label,
                title: summary.title,
                detail: summary.detail
            )
        }
    }

    private func detailSection(label: String, rows: [RuleDetailRow], emptyText: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Text(label)
                .font(.caption.weight(.bold))
                .foregroundStyle(Color.secondary)
                .frame(width: 22, alignment: .trailing)
                .padding(.top, rows.isEmpty ? 1 : 6)

            VStack(alignment: .leading, spacing: 6) {
                if rows.isEmpty {
                    Text(emptyText)
                        .font(.subheadline)
                        .foregroundStyle(Color.secondary)
                        .frame(minHeight: 24, alignment: .center)
                } else {
                    ForEach(rows) { row in
                        ruleDetailRow(row)
                    }
                }
            }
        }
    }

    private func ruleDetailRow(_ row: RuleDetailRow) -> some View {
        // Kinds without parameters ("Move to Trash") would repeat the badge.
        let showsTitle = !row.title.isEmpty && row.title.lowercased() != row.badge.lowercased()
        let title = Text(row.title)
            .font(.callout.weight(.medium))
            .foregroundStyle(Color.primary)
        return VStack(alignment: .leading, spacing: 2) {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    detailBadge(row)
                    if showsTitle {
                        title.lineLimit(1).fixedSize()
                    }
                }
                VStack(alignment: .leading, spacing: 2) {
                    detailBadge(row)
                    if showsTitle {
                        title.lineLimit(2).truncationMode(.middle).padding(.leading, 22)
                    }
                }
            }
            // The detail is usually a path, which needs the pane's full width.
            if let detail = row.detail, !detail.isEmpty {
                Text(detail)
                    .font(.subheadline)
                    .foregroundStyle(Color.secondary)
                    .lineLimit(nil)
                    .truncationMode(.middle)
                    .textSelection(.enabled)
                    .padding(.leading, 22)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 2)
    }

    private func detailBadge(_ row: RuleDetailRow) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: row.icon)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(ForelTheme.accent)
                .frame(width: 14)

            Text(row.badge.uppercased())
                .font(.caption.weight(.bold))
                .foregroundStyle(ForelTheme.accent)
                .lineLimit(1)
                .fixedSize()
                .padding(.horizontal, 7)
                .padding(.vertical, 4)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(ForelTheme.accent.opacity(0.14))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .strokeBorder(ForelTheme.accent.opacity(0.25))
                )
        }
    }

    /// The script file a script action runs, or nil when its script is embedded.
    private func scriptFile(_ action: Action) -> String? {
        guard ScriptSource.of(action) == .file else { return nil }
        let path = action.params[ActionParam.scriptPath]?.stringValue ?? ""
        return path.isEmpty ? nil : path
    }

    private func actionSummary(_ action: Action) -> (title: String, detail: String?) {
        switch action.kind {
        // The badge already names the kind; the path below says where.
        case .moveToFolder, .copyToFolder:
            return ("", action.params[ActionParam.destination]?.stringValue)
        case .rename:
            return ("to \(action.params[ActionParam.pattern]?.stringValue ?? "")", action.params[ActionParam.cleanFileName]?.boolValue == true ? "clean file name" : nil)
        case .sortIntoSubfolder:
            return ("into \(action.params[ActionParam.subfolder]?.stringValue ?? "subfolder")", nil)
        case .syncToFolder, .syncFolders:
            return ("", action.params[ActionParam.destination]?.stringValue)
        case .upload:
            let destination = action.params[ActionParam.uploadURL]?.stringValue ?? ""
            return ("upload", destination.isEmpty ? nil : UploadDestination.displayString(for: destination))
        case .moveToTrash:
            return ("move to Trash", nil)
        case .delete:
            return ("delete permanently", nil)
        case .addTag:
            return ("add \(tagList(action))", nil)
        case .removeTag:
            return ("remove \(tagList(action))", nil)
        case .setColorLabel:
            let color = action.params[ActionParam.color]?.stringValue ?? ""
            return (color.isEmpty ? "clear color label" : "set to \(color)", nil)
        case .addComment:
            return ("add Finder comment", action.params[ActionParam.comment]?.stringValue)
        case .toggleExtension:
            return ("toggle extension visibility", nil)
        case .toggleLock:
            return ("toggle lock", nil)
        case .archive:
            return ("create ZIP archive", nil)
        case .runScript:
            if let file = scriptFile(action) { return ((file as NSString).lastPathComponent, file) }
            let script = action.params[ActionParam.script]?.stringValue ?? ""
            let firstLine = script.split(separator: "\n").first.map(String.init) ?? ""
            return (firstLine.isEmpty ? "run script" : firstLine, nil)
        case .runShortcut:
            let name = action.params[ActionParam.shortcutName]?.stringValue ?? ""
            return (name.isEmpty ? "run shortcut" : name, ActionExecutor.shortcutInputMode(action).label)
        case .runAppleScript, .runJavaScript:
            if let file = scriptFile(action) { return ((file as NSString).lastPathComponent, file) }
            let script = action.params[ActionParam.script]?.stringValue ?? ""
            let firstLine = script.split(separator: "\n").first.map(String.init) ?? ""
            return (firstLine.isEmpty ? action.kind.label : firstLine, nil)
        case .runAutomatorWorkflow:
            return ("run Automator workflow", action.params[ActionParam.workflowPath]?.stringValue)
        case .openApplication:
            let path = action.params[ActionParam.applicationPath]?.stringValue ?? ""
            let appName = path.isEmpty ? "open application" : ((path as NSString).lastPathComponent as NSString).deletingPathExtension
            let detail = ActionExecutor.passesFileToApplication(action) ? "with matched file" : nil
            return (appName, detail)
        case .open:
            return ("open", nil)
        case .showInFinder:
            return ("show in Finder", nil)
        case .makeAlias:
            return ("make alias", action.params[ActionParam.aliasDestination]?.stringValue)
        case .importToLibrary:
            let library = LibraryType(rawValue: action.params[ActionParam.libraryType]?.stringValue ?? "")?.label ?? "Library"
            let playlist = action.params[ActionParam.targetPlaylist]?.stringValue ?? ""
            return ("import to \(library)", playlist.isEmpty ? nil : playlist)
        case .uncompress:
            return ("uncompress ZIP", MoveConflictResolution(rawValue: action.params[ActionParam.onConflict]?.stringValue ?? "")?.label)
        case .runRulesOnFolderContents:
            return ("run rules on folder contents", nil)
        case .ignore:
            return ("ignore", nil)
        case .pause:
            let seconds: String
            let isSingular: Bool
            if case .number(let value) = action.params[ActionParam.pauseSeconds] {
                seconds = value.formatted()
                isSingular = value == 1
            } else {
                seconds = "invalid duration"
                isSingular = false
            }
            return ("pause for \(seconds) second\(isSingular ? "" : "s")", nil)
        case .displayNotification:
            return ("display notification", action.params[ActionParam.notificationTitle]?.stringValue)
        case .convertImage:
            let format = ImageFormat(rawValue: action.params[ActionParam.imageFormat]?.stringValue ?? "")?.label ?? ImageFormat.jpeg.label
            let size = action.params[ActionParam.maxDimension]?.stringValue.flatMap { $0.isEmpty ? nil : "max \($0) px" }
            return ("convert to \(format)", size)
        case .compressPDF:
            return ("compress PDF", nil)
        case .makeSearchablePDF:
            return ("make PDF searchable", nil)
        }
    }

    private func tagList(_ action: Action) -> String {
        if let tags = action.params[ActionParam.tags]?.arrayValue?.compactMap(\.stringValue), !tags.isEmpty {
            return tags.joined(separator: ", ")
        }
        if let tag = action.params["tag"]?.stringValue, !tag.isEmpty {
            return tag
        }
        return "tag"
    }
}

private struct RuleDetailRow: Identifiable {
    let id = UUID()
    let icon: String
    let badge: String
    let title: String
    let detail: String?
}

extension PreviewResult: Identifiable {
    public var id: Int { filesScanned.hashValue ^ matches.count.hashValue ^ reachedMatchLimit.hashValue }
}

extension Rule: Identifiable {}

private struct PreviewSheet: View {
    let result: PreviewResult
    var disabledRuleCount = 0
    let onClose: () -> Void

    private var subtitle: String {
        let count = result.reachedMatchLimit ? "\(result.matches.count)+" : "\(result.matches.count)"
        if result.lookahead != nil {
            return String(localized: "\(result.filesScanned) items scanned · \(count) waiting")
        }
        return String(localized: "\(result.filesScanned) items scanned · \(count) matched")
    }

    private var emptyMessage: String {
        if result.lookahead != nil { return localized("No rule that waits will act on a file here in that time.") }
        guard disabledRuleCount > 0 else { return localized("No files match the current rules.") }
        return String(localized: "No files match the rules that are on. \(disabledRuleCount) rule(s) in this folder are off and weren't checked — turn them on to include them.")
    }

    private var title: String {
        guard let lookahead = result.lookahead else { return "Preview (Dry Run)" }
        let hours = Int(lookahead / 3600)
        return hours == 24 ? "Coming Up in the Next 24 Hours" : String(localized: "Coming Up in the Next \(hours) Hours")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ViewHeader(
                title: title,
                subtitle: subtitle
            )

            ScrollView {
                LazyVStack(spacing: 8) {
                    if result.reachedMatchLimit, let matchLimit = result.matchLimit {
                        HStack(spacing: 8) {
                            Image(systemName: "list.bullet.rectangle")
                                .font(.callout.weight(.semibold))
                                .foregroundStyle(ForelTheme.accent)
                            Text("Showing the first \(matchLimit) matches. Narrow the folder scope or conditions to see fewer results.")
                                .font(.callout.weight(.medium))
                                .foregroundStyle(Color.secondary)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(12)
                        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(ForelTheme.accent.opacity(0.10)))
                    }

                    ForEach(result.matches, id: \.path) { match in
                        FilePreviewRow(match: match)
                    }

                    if result.matches.isEmpty {
                        Text(emptyMessage)
                            .font(.callout)
                            .foregroundStyle(Color.secondary)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 40)
                    }
                }
            }
            .textSelection(.enabled)
            .scrollIndicators(.never)

            HStack {
                Spacer()
                Button("Close", action: onClose).buttonStyle(.bordered)
            }
        }
        .padding(16)
        .frame(width: 860, height: 680)
        .background(ForelTheme.background)
    }
}
