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

/// The rules of the selected folder as a native table, in execution order.
/// Selection is multiple (⌘/⇧), double-click or Return edits, and the
/// context menu carries every per-rule action. Order changes by dragging a
/// row (the row is the drag source, the list the drop target) or with
/// Move Up / Move Down for a single step.
struct RuleTableView: View {
    @EnvironmentObject var model: AppModel
    let rules: [Rule]
    let orderById: [String: Int]
    let matchHints: [String: String]
    /// For Move to / Copy to in the context menu.
    let otherFolders: [WatchedFolder]
    let onEdit: (Rule) -> Void
    let onReview: (Rule) -> Void
    let onExplain: (Rule) -> Void
    let onDelete: ([Rule]) -> Void

    var body: some View {
        Table(of: Rule.self, selection: $model.selectedRuleIds) {
            TableColumn("On") { rule in
                Toggle("", isOn: Binding(get: { rule.enabled }, set: { model.toggleRule(rule, enabled: $0) }))
                    .toggleStyle(.checkbox)
                    .labelsHidden()
                    .help(rule.enabled ? "Disable this rule" : "Enable this rule")
            }
            .width(28)

            TableColumn("#") { rule in
                Text("\(orderById[rule.id] ?? 0)")
                    .font(.subheadline.weight(.semibold).monospacedDigit())
                    .foregroundStyle(Color.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .width(28)
            .alignment(.leading)

            TableColumn("Name") { rule in
                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 4) {
                        Text(rule.name)
                            .font(.callout.weight(.medium))
                            .lineLimit(1)
                        if let linked = model.linkedFolderCounts[rule.id] {
                            Image(systemName: "link")
                                .font(.caption)
                                .foregroundStyle(Color.secondary)
                                .help("Shared with \(linked) other folder\(linked == 1 ? "" : "s")")
                        }
                    }
                    if let hint = matchHints[rule.id] {
                        Text(hint)
                            .font(.caption)
                            .foregroundStyle(ForelTheme.accent)
                            .lineLimit(1)
                    }
                }
                .opacity(rule.enabled ? 1 : 0.55)
            }
            .width(min: 120, ideal: 180)

            TableColumn("If") { rule in
                Text(RuleSummary.conditions(rule))
                    .font(.subheadline)
                    .foregroundStyle(Color.secondary)
                    .lineLimit(1)
                    .help(RuleSummary.conditions(rule))
            }
            .width(min: 120, ideal: 220)
            .alignment(.leading)

            TableColumn("Then") { rule in
                Text(RuleSummary.actions(rule))
                    .font(.subheadline)
                    .foregroundStyle(Color.secondary)
                    .lineLimit(1)
                    .help(RuleSummary.actions(rule))
            }
            .width(min: 120, ideal: 200)
            .alignment(.leading)

            TableColumn("Runs") { rule in
                let stats = model.runStats(for: rule)
                let runs = (stats?.successCount ?? 0) + (stats?.failedCount ?? 0)
                HStack(spacing: 4) {
                    Text(runs == 0 ? "—" : "\(runs)")
                        .font(.subheadline.monospacedDigit())
                        .foregroundStyle(Color.secondary)
                    if let failed = stats?.failedCount, failed > 0 {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.caption)
                            .foregroundStyle(.orange)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .help("Last 30 days: \(stats?.successCount ?? 0) successful, \(stats?.failedCount ?? 0) failed")
            }
            .width(56)
            .alignment(.leading)
        } rows: {
            ForEach(rules) { rule in
                TableRow(rule)
                    .draggable(rule.id)
            }
            .dropDestination(for: String.self) { index, ids in
                dropRules(ids, at: index)
            }
        }
        .contextMenu(forSelectionType: String.self) { ids in
            let targets = rules.filter { ids.contains($0.id) }
            if targets.count == 1, let rule = targets.first {
                Button("Edit…") { onEdit(rule) }
                if model.aiSettings.enabled {
                    Button("Review with AI…") { onReview(rule) }
                    Button("Explain with AI…") { onExplain(rule) }
                }
                Divider()
                Button("Move Up") { model.moveSelectedRule(by: -1) }
                    .disabled(orderById[rule.id] == 1)
                Button("Move Down") { model.moveSelectedRule(by: 1) }
                    .disabled(orderById[rule.id] == rules.count)
                Divider()
                Button("Duplicate") { model.duplicateRule(rule) }
                Button("Copy Share Link") { model.copyShareLink(for: rule) }
                if !otherFolders.isEmpty {
                    Menu("Move to") {
                        ForEach(otherFolders, id: \.id) { folder in
                            Button((folder.path as NSString).lastPathComponent) {
                                model.moveRule(rule, toFolder: folder.id)
                            }
                        }
                    }
                    Menu("Copy to") {
                        ForEach(otherFolders, id: \.id) { folder in
                            Button((folder.path as NSString).lastPathComponent) {
                                model.duplicateRule(rule, toFolder: folder.id)
                            }
                        }
                    }
                }
                Divider()
                Button(rule.enabled ? "Disable" : "Enable") {
                    model.toggleRule(rule, enabled: !rule.enabled)
                }
                Divider()
                Button("Delete…", role: .destructive) { onDelete(targets) }
            } else if !targets.isEmpty {
                Button("Enable") { model.setRulesEnabled(targets, true) }
                Button("Disable") { model.setRulesEnabled(targets, false) }
                Divider()
                Button("Duplicate \(targets.count) Rules") { targets.forEach { model.duplicateRule($0) } }
                Button("Delete \(targets.count) Rules…", role: .destructive) { onDelete(targets) }
            }
        } primaryAction: { ids in
            guard ids.count == 1, let rule = rules.first(where: { ids.contains($0.id) }) else { return }
            onEdit(rule)
        }
        .onKeyPress(.return) {
            guard let rule = model.selectedRule else { return .ignored }
            onEdit(rule)
            return .handled
        }
        .scrollContentBackground(.hidden)
    }

    /// Reorders execution order after a drag: the dragged rule goes where the
    /// row at `index` is now (or after the last row). Worked out on the
    /// folder's full rule list, so it also lands sensibly while a search
    /// filters the table. See `RuleOrdering.idsAfterDrop`.
    private func dropRules(_ ids: [String], at index: Int) {
        guard let id = ids.first,
              let ordered = RuleOrdering.idsAfterDrop(all: model.rules.map(\.id), visible: rules.map(\.id), dragging: id, at: index)
        else { return }
        model.reorderRules(ordered)
    }
}

/// Right-hand inspector: what the selected rule does and how it has been
/// doing, with the common actions on it. Without a single selection it says so.
struct RuleInspector: View {
    @EnvironmentObject var model: AppModel
    let rules: [Rule]
    let onEdit: (Rule) -> Void

    /// Read from the model rather than passed in, so the inspector follows
    /// every selection change, including ⌘-clicks that add to it.
    private var selectedRules: [Rule] {
        rules.filter { model.selectedRuleIds.contains($0.id) }
    }

    var body: some View {
        if selectedRules.count == 1, let rule = selectedRules.first {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(rule.name)
                            .font(.title3.weight(.semibold))
                            .foregroundStyle(Color.primary)
                            .textSelection(.enabled)
                        Spacer()
                        Toggle("", isOn: Binding(get: { rule.enabled }, set: { model.toggleRule(rule, enabled: $0) }))
                            .toggleStyle(.switch)
                            .controlSize(.small)
                            .labelsHidden()
                            .help(rule.enabled ? "Disable this rule" : "Enable this rule")
                    }

                    RuleDetails(rule: rule)

                    Divider().overlay(ForelTheme.divider)

                    VStack(alignment: .leading, spacing: 8) {
                        infoRow("arrow.down.to.line.compact", "Scope", scopeText(rule))
                        infoRow("clock", "Last matched", lastMatchedText(rule))
                        infoRow("chart.bar", "Last 30 days", statsText(rule))
                    }

                    HStack(spacing: 8) {
                        Button {
                            onEdit(rule)
                        } label: {
                            Label("Edit", systemImage: "pencil")
                        }
                        .buttonStyle(.borderedProminent)

                        Button {
                            model.copyShareLink(for: rule)
                        } label: {
                            Label("Share Link", systemImage: "link")
                        }
                        .buttonStyle(.bordered)
                    }
                }
                .padding(14)
            }
            .scrollIndicators(.never)
        } else if selectedRules.count > 1 {
            ContentUnavailableView {
                Label("\(selectedRules.count) rules selected", systemImage: "checklist")
            } description: {
                Text("Use the Actions menu in the toolbar, or right-click the rules, to change them together.")
            }
        } else {
            ContentUnavailableView {
                Label("No rule selected", systemImage: "line.3.horizontal.decrease.circle")
            } description: {
                Text("Select a rule to see what it does.")
            }
        }
    }

    private func infoRow(_ icon: String, _ label: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: icon)
                .font(.subheadline)
                .foregroundStyle(Color.secondary)
                .frame(width: 14)
            Text(label)
                .font(.subheadline)
                .foregroundStyle(Color.secondary)
                .frame(width: 84, alignment: .leading)
            Text(value)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(Color.primary)
                .textSelection(.enabled)
        }
    }

    private func scopeText(_ rule: Rule) -> String {
        switch rule.recursionDepth {
        case nil: return String(localized: "This folder and all subfolders")
        case 0?: return String(localized: "This folder only")
        case let depth?: return String(localized: "\(depth) level\(depth == 1 ? "" : "s") of subfolders")
        }
    }

    private func lastMatchedText(_ rule: Rule) -> String {
        guard let date = model.db.withLock({ db in try? db.getRuleLastMatchedAt(ruleId: rule.id) }) else {
            return String(localized: "Never")
        }
        return date.formatted(date: .abbreviated, time: .shortened)
    }

    private func statsText(_ rule: Rule) -> String {
        guard let stats = model.runStats(for: rule), stats.successCount + stats.failedCount > 0 else {
            return String(localized: "No runs")
        }
        return stats.failedCount == 0
            ? String(localized: "\(stats.successCount) successful")
            : String(localized: "\(stats.successCount) successful, \(stats.failedCount) failed")
    }
}

/// One-line summaries of a rule's conditions and actions, for the table.
enum RuleSummary {
    static func conditions(_ rule: Rule) -> String {
        let terms = RuleSearch.searchableTerms(of: rule).filter { $0.field == .condition }.map(\.text)
        guard !terms.isEmpty else { return String(localized: "Every file") }
        let joiner: String
        switch rule.conditionGroups.count == 1 ? rule.conditionGroups[0].match : rule.conditionMatch {
        case .any: joiner = String(localized: " or ")
        default: joiner = String(localized: " and ")
        }
        let text = terms.joined(separator: joiner)
        return rule.conditionMatch == .none && rule.conditionGroups.count > 1 ? String(localized: "None of: \(text)") : text
    }

    static func actions(_ rule: Rule) -> String {
        let kinds = rule.actions.sorted { $0.position < $1.position }.map(\.kind.label)
        return kinds.isEmpty ? String(localized: "Nothing") : kinds.joined(separator: " → ")
    }
}
