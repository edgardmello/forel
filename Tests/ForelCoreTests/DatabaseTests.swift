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

import Testing
import Foundation
import SQLite3
@testable import ForelCore

@Suite struct DatabaseTests {
    func makeDB() throws -> Database {
        try Database(path: ":memory:")
    }

    @Test func sharingPropagatesBasicsAndGroupedConditionsWhileKeepingLocalSettings() throws {
        let dir = TempDir()
        let db = try Database(path: dir.path + "/forel.db")
        let source = WatchedFolder(path: dir.dir("Source"))
        let target = WatchedFolder(path: dir.dir("Target"))
        let third = WatchedFolder(path: dir.dir("Third"))
        for folder in [source, target, third] { try db.insertFolder(folder) }
        try db.insertRule(makeRule(folderId: target.id, name: "Existing rule"))

        var original = makeRule(folderId: source.id, name: "Documents", recursionDepth: 2)
        original.conditions = [makeCondition(.extension_, .is, "pdf", ruleId: original.id)]
        original.actions = [makeAction(.rename, .object(["pattern": .string("source.pdf")]), ruleId: original.id)]
        try db.saveRule(original, sharingWith: [target.id, third.id])
        try db.saveRule(original, sharingWith: [target.id, third.id])

        let reopened = try Database(path: dir.path + "/forel.db")
        let targetRules = try reopened.listRules(folderId: target.id)
        #expect(targetRules.count == 2)
        var linked = try #require(targetRules.last)
        #expect(linked.id != original.id)
        #expect(!linked.enabled)
        #expect(linked.actions.isEmpty)
        #expect(linked.priority == 1)
        #expect(linked.recursionDepth == 2)
        #expect(linked.conditions.map(\.value) == ["pdf"])
        #expect(linked.conditions.map(\.ruleId) == [linked.id])
        #expect(try reopened.linkedFolderIds(for: linked.id) == [source.id, third.id])
        #expect(throws: SQLiteError.self) { try reopened.moveRule(linked.id, toFolder: source.id) }

        linked.name = "Reports"
        linked.recursionDepth = nil
        linked.conditionMatch = .any
        linked.conditionGroups.append(ConditionGroup(match: .all, conditions: [
            makeCondition(.name, .contains, "Report", ruleId: linked.id)
        ]))
        linked.actions = [makeAction(.rename, .object(["pattern": .string("target.pdf")]), ruleId: linked.id)]
        try reopened.updateRule(linked)

        let updated = try #require(try db.listRules(folderId: source.id).first)
        #expect(updated.name == "Reports")
        #expect(updated.recursionDepth == nil)
        #expect(updated.conditionMatch == .any)
        #expect(updated.conditionGroups.map(\.match) == linked.conditionGroups.map(\.match))
        #expect(updated.conditions.map(\.value) == ["pdf", "Report"])
        #expect(updated.conditions.allSatisfy { $0.ruleId == original.id })
        #expect(updated.enabled)
        #expect(updated.actions == original.actions)
        #expect(try db.listRules(folderId: third.id).first?.name == "Reports")

        let copy = updated.duplicated(inFolder: third.id)
        try db.insertRule(copy)
        #expect(try db.linkedFolderIds(for: copy.id).isEmpty)

        linked.name = "Local reports"
        try reopened.saveRule(linked, sharingWith: [], unlink: true)
        try reopened.deleteFolder(source.id)
        #expect(try db.linkedFolderIds(for: linked.id).isEmpty)
        #expect(try db.listRules(folderId: target.id).last == linked)
        #expect(try db.listRules(folderId: third.id).first?.name == "Reports")
    }

    @Test func failedSharingRollsBackEditsAndNewLinks() throws {
        let db = try makeDB()
        let source = WatchedFolder(path: "/tmp/forel-sharing-source")
        let target = WatchedFolder(path: "/tmp/forel-sharing-target")
        try db.insertFolder(source)
        try db.insertFolder(target)
        var original = makeRule(folderId: source.id, name: "Original")
        try db.insertRule(original)
        original.name = "Edited"

        #expect(throws: SQLiteError.self) {
            try db.saveRule(original, sharingWith: [target.id, "missing-folder"])
        }
        #expect(try db.listRules(folderId: source.id).first?.name == "Original")
        #expect(try db.linkedFolderIds(for: original.id).isEmpty)
        #expect(try db.listRules(folderId: target.id).isEmpty)
    }

    @Test func reorderedActionsArePersistedInTheirNewOrder() throws {
        let db = try makeDB()
        let folder = WatchedFolder(path: "/tmp/forel-test-\(UUID().uuidString)")
        try db.insertFolder(folder)
        var rule = makeRule(folderId: folder.id, name: "ordered")
        rule.actions = [
            makeAction(.addTag, .object(["tag": .string("A")]), position: 0, ruleId: rule.id),
            makeAction(.addTag, .object(["tag": .string("B")]), position: 1, ruleId: rule.id),
            makeAction(.addTag, .object(["tag": .string("C")]), position: 2, ruleId: rule.id),
        ]
        try db.insertRule(rule)
        let tags = { (rule: Rule) in rule.actions.map { $0.params["tag"]?.stringValue } }
        #expect(tags(try #require(try db.listRules(folderId: folder.id).first)) == ["A", "B", "C"])

        // Chevron: move B up, then drag C to the very top.
        rule.actions.moveAction(at: 1, by: -1)
        rule.actions.moveAction(id: rule.actions[2].id, toInsertionIndex: 0)
        try db.updateRule(rule)

        let reloaded = try #require(try db.listRules(folderId: folder.id).first)
        #expect(tags(reloaded) == ["C", "B", "A"])
        #expect(reloaded.actions.map(\.position) == [0, 1, 2])
    }

    @Test func countRulesIncludesEveryWatchedFolder() throws {
        let db = try makeDB()
        #expect(try db.countRules() == 0)

        let first = WatchedFolder(path: "/tmp/forel-test-\(UUID().uuidString)")
        let second = WatchedFolder(path: "/tmp/forel-test-\(UUID().uuidString)")
        try db.insertFolder(first)
        try db.insertFolder(second)
        try db.insertRule(makeRule(folderId: first.id, name: "first A"))
        try db.insertRule(makeRule(folderId: first.id, name: "first B"))
        try db.insertRule(makeRule(folderId: second.id, name: "second A"))

        #expect(try db.countRules() == 3)
    }

    @Test func moveRuleKeepsIdentityAndContentsAndAppendsInTarget() throws {
        let db = try makeDB()
        let first = WatchedFolder(path: "/tmp/forel-test-\(UUID().uuidString)")
        let second = WatchedFolder(path: "/tmp/forel-test-\(UUID().uuidString)")
        try db.insertFolder(first)
        try db.insertFolder(second)

        var source = makeRule(folderId: first.id, name: "RGI")
        source.actions = [makeAction(.addTag, .object([ActionParam.tags: .stringArray(["rgi"])]), ruleId: source.id)]
        try db.insertRule(source)
        try db.insertRule(makeRule(folderId: second.id, name: "existing"))

        try db.moveRule(source.id, toFolder: second.id)

        #expect(try db.listRules(folderId: first.id).isEmpty)
        let moved = try #require(try db.listRules(folderId: second.id).last)
        #expect(moved.id == source.id)
        #expect(moved.name == "RGI")
        #expect(moved.actions.map(\.kind) == [.addTag])
    }

    @Test func duplicatedRuleGetsFreshIdsAndStartsDisabled() throws {
        let original = makeRule(
            folderId: "folder",
            name: "RGI",
            conditions: [makeCondition(.name, .contains, "Invoice", ruleId: "", caseInsensitive: true)],
            actions: [makeAction(.rename, .object([ActionParam.pattern: .string("{name}")]), ruleId: "")]
        )

        let copy = original.duplicated()

        #expect(copy.id != original.id)
        #expect(copy.folderId == original.folderId)
        #expect(copy.name == "RGI (copy)")
        #expect(!copy.enabled)
        #expect(copy.conditionGroups.flatMap(\.conditions).allSatisfy { $0.ruleId == copy.id && $0.id != original.conditionGroups[0].conditions[0].id })
        #expect(copy.actions.allSatisfy { $0.ruleId == copy.id })
        #expect(copy.conditions[0].caseInsensitive)

        let elsewhere = original.duplicated(inFolder: "other")
        #expect(elsewhere.folderId == "other")
    }

    @Test func menuBarIconPreferenceRoundTrips() throws {
        let db = try makeDB()


        try db.setSetting("show_menu_bar_icon", "0")
        #expect(try db.getSetting("show_menu_bar_icon") == "0")

        try db.setSetting("show_menu_bar_icon", "1")
        #expect(try db.getSetting("show_menu_bar_icon") == "1")
    }

    @Test func conditionCaseOptionRoundTrips() throws {
        let db = try makeDB()
        let folder = WatchedFolder(path: "/tmp/forel-test-\(UUID().uuidString)")
        try db.insertFolder(folder)
        var rule = makeRule(folderId: folder.id, name: "screenshots")
        rule.conditions = [makeCondition(.name, .contains, "cleanshot", ruleId: rule.id, caseInsensitive: true)]
        try db.insertRule(rule)
        #expect(try db.listRules(folderId: folder.id).first?.conditions.first?.caseInsensitive == true)

        var edited = rule
        edited.conditions[0].caseInsensitive = false
        try db.saveRule(edited, sharingWith: [])
        #expect(try db.listRules(folderId: folder.id).first?.conditions.first?.caseInsensitive == false)
    }

    @Test func ruleRoundTripPreservesNoneConditionMatching() throws {
        let db = try makeDB()
        let folder = WatchedFolder(path: "/tmp/forel-test-\(UUID().uuidString)")
        try db.insertFolder(folder)
        let rule = makeRule(folderId: folder.id, name: "not drafts", conditionMatch: .none)

        try db.insertRule(rule)

        #expect(try db.listRules(folderId: folder.id).first?.conditionMatch == ConditionMatch.none)
    }

    @Test func ruleRoundTripPreservesTagAndColorVariants() throws {
        let db = try makeDB()
        let folder = WatchedFolder(path: "/tmp/forel-test-\(UUID().uuidString)")
        try db.insertFolder(folder)
        var rule = makeRule(folderId: folder.id, name: "tagged images")
        try db.insertRule(rule)

        rule.conditionMatch = .any
        rule.conditions = [
            makeCondition(.tags, .is, "Project", ruleId: rule.id),
            makeCondition(.sizeBytes, .greaterThan, "1 MB", ruleId: rule.id),
        ]
        rule.actions = [
            makeAction(.setColorLabel, .object(["color": .string("Blue")]), position: 2, ruleId: rule.id),
            makeAction(.addTag, .object(["tag": .string("Reviewed")]), position: 1, ruleId: rule.id),
        ]
        try db.updateRule(rule)

        let rules = try db.listRules(folderId: folder.id)
        #expect(rules.count == 1)
        let loaded = rules[0]
        #expect(loaded.conditionMatch == .any)
        #expect(loaded.conditions[0].kind == .tags)
        #expect(loaded.conditions[1].kind == .sizeBytes)
        #expect(loaded.actions[0].kind == .addTag)
        #expect(loaded.actions[0].params == .object(["tag": .string("Reviewed")]))
        #expect(loaded.actions[1].kind == .setColorLabel)
        #expect(loaded.recursionDepth == 0)
    }

    @Test func insertRulePersistsInitialConditionsAndActions() throws {
        let db = try makeDB()
        let folder = WatchedFolder(path: "/tmp/forel-test-\(UUID().uuidString)")
        try db.insertFolder(folder)
        var saved = makeRule(folderId: folder.id, name: "new complete rule", conditionMatch: .any)
        saved.conditions = [
            makeCondition(.name, .contains, "(1)", ruleId: saved.id),
            makeCondition(.name, .contains, "(2)", ruleId: saved.id),
        ]
        saved.actions = [
            makeAction(.delete, .object([:]), position: 0, ruleId: saved.id),
        ]

        try db.insertRule(saved)

        let loaded = try #require(db.listRules(folderId: folder.id).first)
        #expect(loaded.name == "new complete rule")
        #expect(loaded.conditionMatch == .any)
        #expect(loaded.conditions.map(\.value) == ["(1)", "(2)"])
        #expect(loaded.conditions.allSatisfy { $0.ruleId == saved.id })
        #expect(loaded.actions.count == 1)
        #expect(loaded.actions[0].kind == .delete)
        #expect(loaded.actions[0].ruleId == saved.id)
    }

    @Test func ruleRoundTripPreservesEditorConditionFormatsAndScope() throws {
        let db = try makeDB()
        let folder = WatchedFolder(path: "/tmp/forel-test-\(UUID().uuidString)")
        try db.insertFolder(folder)
        var rule = makeRule(folderId: folder.id, name: "editor formats", recursionDepth: 3)
        try db.insertRule(rule)

        rule.conditions = [
            makeCondition(.createdAt, .withinLast, "7 weeks", ruleId: rule.id),
            makeCondition(.dateModified, .before, "2026-06-17", ruleId: rule.id),
            makeCondition(.sizeBytes, .greaterThan, "12 MB", ruleId: rule.id),
            makeCondition(.kind, .isNot, "archive", ruleId: rule.id),
        ]
        try db.updateRule(rule)

        let loaded = try #require(db.listRules(folderId: folder.id).first)
        #expect(loaded.recursionDepth == 3)
        #expect(loaded.conditions.map(\.kind) == [.createdAt, .dateModified, .sizeBytes, .kind])
        #expect(loaded.conditions.map(\.operator) == [.withinLast, .before, .greaterThan, .isNot])
        #expect(loaded.conditions.map(\.value) == ["7 weeks", "2026-06-17", "12 MB", "archive"])

        loaded.conditions.forEach { condition in
            #expect(condition.ruleId == rule.id)
        }
    }

    @Test func ruleRoundTripPreservesAllLevelsScope() throws {
        let db = try makeDB()
        let folder = WatchedFolder(path: "/tmp/forel-test-\(UUID().uuidString)")
        try db.insertFolder(folder)
        let rule = makeRule(folderId: folder.id, name: "all levels", recursionDepth: nil)

        try db.insertRule(rule)

        let loaded = try #require(db.listRules(folderId: folder.id).first)
        #expect(loaded.recursionDepth == nil)
    }

    @Test func openApplicationActionSurvivesDatabaseRoundTrip() throws {
        let db = try makeDB()
        let folder = WatchedFolder(path: "/tmp/forel-test-\(UUID().uuidString)")
        try db.insertFolder(folder)
        var rule = makeRule(folderId: folder.id, name: "open in app")
        rule.actions = [
            makeAction(.openApplication, .object([
                ActionParam.applicationPath: .string("/Applications/TextEdit.app"),
                ActionParam.passFileToApplication: .bool(true),
            ]), position: 0, ruleId: rule.id),
        ]

        try db.insertRule(rule)

        let loaded = try #require(db.listRules(folderId: folder.id).first)
        let action = try #require(loaded.actions.first)
        #expect(action.kind == .openApplication)
        #expect(action.params[ActionParam.applicationPath]?.stringValue == "/Applications/TextEdit.app")
        #expect(action.params[ActionParam.passFileToApplication]?.boolValue == true)
    }

    @Test func insertFolderAppendsToOrder() throws {
        let db = try makeDB()
        try db.insertFolder(WatchedFolder(path: "/tmp/forel-test-\(UUID().uuidString)-first"))
        try db.insertFolder(WatchedFolder(path: "/tmp/forel-test-\(UUID().uuidString)-second"))
        try db.insertFolder(WatchedFolder(path: "/tmp/forel-test-\(UUID().uuidString)-third"))

        let loaded = try db.listFolders()
        #expect(loaded.map(\.priority) == [0, 1, 2])
    }

    @Test func reorderFoldersPersistsRequestedOrder() throws {
        let db = try makeDB()
        let first = WatchedFolder(path: "/tmp/forel-test-\(UUID().uuidString)-first")
        let second = WatchedFolder(path: "/tmp/forel-test-\(UUID().uuidString)-second")
        let third = WatchedFolder(path: "/tmp/forel-test-\(UUID().uuidString)-third")
        try db.insertFolder(first)
        try db.insertFolder(second)
        try db.insertFolder(third)

        try db.reorderFolders([third.id, first.id, second.id])

        let loaded = try db.listFolders()
        #expect(loaded.map(\.path) == [third.path, first.path, second.path])
        #expect(loaded.map(\.priority) == [0, 1, 2])
    }

    @Test func reorderFoldersRejectsInvalidFolderSets() throws {
        let db = try makeDB()
        let first = WatchedFolder(path: "/tmp/forel-test-\(UUID().uuidString)-first")
        let second = WatchedFolder(path: "/tmp/forel-test-\(UUID().uuidString)-second")
        try db.insertFolder(first)
        try db.insertFolder(second)

        #expect(throws: (any Error).self) {
            try db.reorderFolders([first.id])
        }
        #expect(throws: (any Error).self) {
            try db.reorderFolders([first.id, first.id])
        }
        #expect(throws: (any Error).self) {
            try db.reorderFolders([first.id, UUID().uuidString])
        }
    }

    @Test func updateFolderPathPreservesFolderRulesAndOrder() throws {
        let db = try makeDB()
        let first = WatchedFolder(path: "/tmp/forel-test-\(UUID().uuidString)-first")
        let second = WatchedFolder(path: "/tmp/forel-test-\(UUID().uuidString)-second")
        try db.insertFolder(first)
        try db.insertFolder(second)
        try db.insertRule(makeRule(folderId: first.id, name: "kept rule"))

        let updatedPath = "/tmp/forel-test-\(UUID().uuidString)-updated"
        try db.updateFolderPath(first.id, path: updatedPath)

        let folders = try db.listFolders()
        #expect(folders.map(\.id) == [first.id, second.id])
        #expect(folders.map(\.path) == [updatedPath, second.path])
        #expect(folders.map(\.priority) == [0, 1])

        let rules = try db.listRules(folderId: first.id)
        #expect(rules.map(\.name) == ["kept rule"])
    }

    @Test func updateFolderPathRejectsDuplicatePath() throws {
        let db = try makeDB()
        let first = WatchedFolder(path: "/tmp/forel-test-\(UUID().uuidString)-first")
        let second = WatchedFolder(path: "/tmp/forel-test-\(UUID().uuidString)-second")
        try db.insertFolder(first)
        try db.insertFolder(second)

        #expect(throws: (any Error).self) {
            try db.updateFolderPath(first.id, path: second.path)
        }

        let folders = try db.listFolders()
        #expect(folders.map(\.path) == [first.path, second.path])
    }

    @Test func insertRuleAppendsToFolderOrder() throws {
        let db = try makeDB()
        let folder = WatchedFolder(path: "/tmp/forel-test-\(UUID().uuidString)")
        try db.insertFolder(folder)

        try db.insertRule(makeRule(folderId: folder.id, name: "first"))
        try db.insertRule(makeRule(folderId: folder.id, name: "second"))
        try db.insertRule(makeRule(folderId: folder.id, name: "third"))

        let loaded = try db.listRules(folderId: folder.id)
        #expect(loaded.map(\.priority) == [0, 1, 2])
    }

    @Test func reorderRulesPersistsRequestedOrder() throws {
        let db = try makeDB()
        let folder = WatchedFolder(path: "/tmp/forel-test-\(UUID().uuidString)")
        try db.insertFolder(folder)

        let first = makeRule(folderId: folder.id, name: "first")
        let second = makeRule(folderId: folder.id, name: "second")
        let third = makeRule(folderId: folder.id, name: "third")
        try db.insertRule(first)
        try db.insertRule(second)
        try db.insertRule(third)

        try db.reorderRules(folderId: folder.id, ruleIds: [third.id, first.id, second.id])

        let loaded = try db.listRules(folderId: folder.id)
        #expect(loaded.map(\.name) == ["third", "first", "second"])
        #expect(loaded.map(\.priority) == [0, 1, 2])
    }

    @Test func reorderRulesRejectsInvalidRuleSets() throws {
        let db = try makeDB()
        let folder = WatchedFolder(path: "/tmp/forel-test-\(UUID().uuidString)")
        let other = WatchedFolder(path: "/tmp/forel-test-\(UUID().uuidString)")
        try db.insertFolder(folder)
        try db.insertFolder(other)

        let first = makeRule(folderId: folder.id, name: "first")
        let second = makeRule(folderId: folder.id, name: "second")
        let otherRule = makeRule(folderId: other.id, name: "other")
        try db.insertRule(first)
        try db.insertRule(second)
        try db.insertRule(otherRule)

        #expect(throws: (any Error).self) {
            try db.reorderRules(folderId: folder.id, ruleIds: [first.id])
        }
        #expect(throws: (any Error).self) {
            try db.reorderRules(folderId: folder.id, ruleIds: [first.id, first.id])
        }
        #expect(throws: (any Error).self) {
            try db.reorderRules(folderId: folder.id, ruleIds: [first.id, otherRule.id])
        }
    }

    @Test func updateRuleRollsBackWhenReplacingChildrenFails() throws {
        let db = try makeDB()
        let folder = WatchedFolder(path: "/tmp/forel-test-\(UUID().uuidString)")
        try db.insertFolder(folder)
        var original = makeRule(folderId: folder.id, name: "original")
        try db.insertRule(original)

        original.conditions = [makeCondition(.name, .contains, "invoice", ruleId: original.id)]
        try db.updateRule(original)

        var invalid = original
        invalid.name = "updated"
        invalid.conditions = [makeCondition(.extension_, .is, "pdf", ruleId: "missing-rule-id")]

        #expect(throws: (any Error).self) {
            try db.updateRule(invalid)
        }

        let rules = try db.listRules(folderId: folder.id)
        #expect(rules.count == 1)
        #expect(rules[0].name == "original")
        #expect(rules[0].conditions.count == 1)
        #expect(rules[0].conditions[0].value == "invoice")
    }

    @Test func historyRoundTripInsertListMarkAndClear() throws {
        let db = try makeDB()
        let entries = [
            HistoryEntry(batchId: "batch-1", ruleId: "rule", ruleName: "demo", actionKind: .moveToFolder, originalPath: "/from", resultPath: "/to", undo: .object(["kind": .string("none")]), reversible: true),
            HistoryEntry(
                batchId: "batch-1", ruleId: "rule", ruleName: "demo", actionKind: .runScript,
                originalPath: "/from", resultPath: "/to", undo: .object(["kind": .string("none")]),
                reversible: false, status: .failed, message: "script exited with status 1"
            ),
        ]
        try db.insertHistoryEntries(entries)

        #expect(try db.listHistory().count == 2)
        #expect(try db.listHistoryBatch("batch-1").count == 2)

        try db.markHistoryUndone(entries[0].id)
        let reloaded = try db.getHistoryEntry(entries[0].id)
        #expect(reloaded?.status == .undone)
        #expect(reloaded?.reversible == true)
        let failed = try db.getHistoryEntry(entries[1].id)
        #expect(failed?.status == .failed)
        #expect(failed?.message == "script exited with status 1")

        try db.clearHistory()
        #expect(try db.listHistory().isEmpty)
    }

    @Test func historyCanBePagedAndFilteredByDirectory() throws {
        let db = try makeDB()
        let entries = [
            HistoryEntry(
                id: "older",
                batchId: "batch-1",
                ruleId: "rule",
                ruleName: "demo",
                actionKind: .moveToFolder,
                originalPath: "/tmp/inbox/a.txt",
                resultPath: "/tmp/archive/a.txt",
                undo: .object(["kind": .string("none")]),
                reversible: true,
                createdAt: "2026-06-20T10:00:00Z"
            ),
            HistoryEntry(
                id: "newer",
                batchId: "batch-2",
                ruleId: "rule",
                ruleName: "demo",
                actionKind: .moveToFolder,
                originalPath: "/tmp/inbox/sub/b.txt",
                resultPath: "/tmp/archive/b.txt",
                undo: .object(["kind": .string("none")]),
                reversible: true,
                createdAt: "2026-06-20T11:00:00Z"
            ),
            HistoryEntry(
                id: "prefix-neighbor",
                batchId: "batch-3",
                ruleId: "rule",
                ruleName: "demo",
                actionKind: .moveToFolder,
                originalPath: "/tmp/inbox-other/c.txt",
                resultPath: "/tmp/archive/c.txt",
                undo: .object(["kind": .string("none")]),
                reversible: true,
                createdAt: "2026-06-20T12:00:00Z"
            ),
        ]
        try db.insertHistoryEntries(entries)

        #expect(try db.countHistory() == 3)
        #expect(try db.listHistory(limit: 1).map(\.id) == ["prefix-neighbor"])
        #expect(try db.listHistory(limit: 1, offset: 1).map(\.id) == ["newer"])

        let filtered = try db.listHistory(limit: 10, directoryPath: "/tmp/inbox")
        #expect(try db.countHistory(directoryPath: "/tmp/inbox") == 2)
        #expect(filtered.map(\.id) == ["newer", "older"])
    }

    @Test func ruleRunStatsCountsSuccessAndFailedWithinWindowPerRule() throws {
        let db = try makeDB()
        let now = ISO8601DateFormatter.forelUTC.string(from: Date())
        let tooOld = ISO8601DateFormatter.forelUTC.string(from: Date().addingTimeInterval(-40 * 86400))
        let entries = [
            HistoryEntry(
                batchId: "b1", ruleId: "rule-a", ruleName: "Archive PDFs", actionKind: .moveToFolder,
                originalPath: "/a1", resultPath: "/a1-out", undo: .object(["kind": .string("none")]),
                reversible: true, status: .applied, createdAt: now
            ),
            HistoryEntry(
                batchId: "b1", ruleId: "rule-a", ruleName: "Archive PDFs", actionKind: .moveToFolder,
                originalPath: "/a2", resultPath: "/a2-out", undo: .object(["kind": .string("none")]),
                reversible: true, status: .undone, createdAt: now
            ),
            HistoryEntry(
                batchId: "b1", ruleId: "rule-a", ruleName: "Archive PDFs", actionKind: .moveToFolder,
                originalPath: "/a3", resultPath: "/a3-out", undo: .object(["kind": .string("none")]),
                reversible: false, status: .failed, createdAt: now
            ),
            HistoryEntry(
                batchId: "b2", ruleId: "rule-b", ruleName: "Run Script", actionKind: .runScript,
                originalPath: "/b1", resultPath: "/b1", undo: .object(["kind": .string("none")]),
                reversible: false, status: .failed, createdAt: now
            ),
            // Older than the 30-day window: must not be counted.
            HistoryEntry(
                batchId: "b3", ruleId: "rule-a", ruleName: "Archive PDFs", actionKind: .moveToFolder,
                originalPath: "/old", resultPath: "/old-out", undo: .object(["kind": .string("none")]),
                reversible: true, status: .applied, createdAt: tooOld
            ),
        ]
        try db.insertHistoryEntries(entries)

        let stats = try db.ruleRunStats(sinceDays: 30).sorted { $0.ruleName < $1.ruleName }
        #expect(stats.count == 2)
        #expect(stats[0].ruleName == "Archive PDFs")
        #expect(stats[0].successCount == 2)
        #expect(stats[0].failedCount == 1)
        #expect(stats[1].ruleName == "Run Script")
        #expect(stats[1].successCount == 0)
        #expect(stats[1].failedCount == 1)
    }

    @Test func migrationRejectsNewerSchemaVersions() throws {
        let path = NSTemporaryDirectory().appending("forel-db-test-\(UUID().uuidString).sqlite")
        defer { try? FileManager.default.removeItem(atPath: path) }

        var raw: OpaquePointer?
        #expect(sqlite3_open(path, &raw) == SQLITE_OK)
        #expect(sqlite3_exec(raw, "PRAGMA user_version = 99;", nil, nil, nil) == SQLITE_OK)
        sqlite3_close(raw)

        #expect(throws: (any Error).self) {
            _ = try Database(path: path)
        }
    }
}

// MARK: - Condition groups

@Suite struct DatabaseConditionGroupTests {
    func makeDB() throws -> Database {
        try Database(path: ":memory:")
    }


@Test func conditionGroupsRoundTripPreservingOrderAndMatches() throws {
    let db = try makeDB()
    let folder = WatchedFolder(path: "/tmp/forel-test-\(UUID().uuidString)")
    try db.insertFolder(folder)
    var rule = makeRule(folderId: folder.id, name: "grouped", conditionMatch: .all)
    rule.conditionGroups = [
        ConditionGroup(match: .any, conditions: [
            makeCondition(.extension_, .is, "pdf", ruleId: rule.id),
            makeCondition(.extension_, .is, "doc", ruleId: rule.id),
        ]),
        ConditionGroup(match: .all, conditions: [
            makeCondition(.name, .contains, "report", ruleId: rule.id),
        ]),
    ]
    rule.actions = [makeAction(.addTag, .object(["tag": .string("x")]), ruleId: rule.id)]

    try db.insertRule(rule)

    let loaded = try #require(try db.listRules(folderId: folder.id).first)
    #expect(loaded.conditionMatch == .all)
    #expect(loaded.conditionGroups.count == 2)
    #expect(loaded.conditionGroups[0].match == .any)
    #expect(loaded.conditionGroups[0].conditions.map(\.value) == ["pdf", "doc"])
    #expect(loaded.conditionGroups[1].match == .all)
    #expect(loaded.conditionGroups[1].conditions.map(\.value) == ["report"])
    #expect(loaded.conditions.map(\.value) == ["pdf", "doc", "report"])

    var updated = loaded
    updated.conditionGroups.reverse()
    try db.updateRule(updated)
    let reloaded = try #require(try db.listRules(folderId: folder.id).first)
    #expect(reloaded.conditionGroups.map(\.match) == [.all, .any])
}

@Test func legacyFlatRulesMigrateIntoASingleGroup() throws {
    let path = NSTemporaryDirectory() + "forel-migration-\(UUID().uuidString).db"
    defer { try? FileManager.default.removeItem(atPath: path) }

    // Hand-build a version-8 database in the pre-group shape.
    let sqlite = try {
        var handle: OpaquePointer?
        guard sqlite3_open(path, &handle) == SQLITE_OK, let handle else {
            throw SQLiteError("could not open \(path)")
        }
        return handle
    }()
    defer { sqlite3_close(sqlite) }
    func exec(_ sql: String) throws {
        guard sqlite3_exec(sqlite, sql, nil, nil, nil) == SQLITE_OK else {
            throw SQLiteError(String(cString: sqlite3_errmsg(sqlite)))
        }
    }
    try exec("""
        CREATE TABLE watched_folders (id TEXT PRIMARY KEY, path TEXT NOT NULL UNIQUE, enabled INTEGER NOT NULL DEFAULT 1, priority INTEGER NOT NULL DEFAULT 0, created_at TEXT NOT NULL);
        CREATE TABLE rules (id TEXT PRIMARY KEY, folder_id TEXT NOT NULL REFERENCES watched_folders(id) ON DELETE CASCADE, name TEXT NOT NULL, enabled INTEGER NOT NULL DEFAULT 1, condition_match TEXT NOT NULL DEFAULT 'all', recursion_depth INTEGER NOT NULL DEFAULT 0, priority INTEGER NOT NULL DEFAULT 0, created_at TEXT NOT NULL);
        CREATE TABLE conditions (id TEXT PRIMARY KEY, rule_id TEXT NOT NULL REFERENCES rules(id) ON DELETE CASCADE, kind TEXT NOT NULL, operator TEXT NOT NULL, value TEXT NOT NULL);
        CREATE TABLE actions (id TEXT PRIMARY KEY, rule_id TEXT NOT NULL REFERENCES rules(id) ON DELETE CASCADE, kind TEXT NOT NULL, params TEXT NOT NULL, position INTEGER NOT NULL DEFAULT 0);
        CREATE TABLE custom_tags (name TEXT PRIMARY KEY);
        CREATE TABLE action_history (id TEXT PRIMARY KEY, batch_id TEXT NOT NULL, rule_id TEXT, rule_name TEXT NOT NULL, action_kind TEXT NOT NULL, original_path TEXT NOT NULL, result_path TEXT NOT NULL, undo TEXT NOT NULL, reversible INTEGER NOT NULL DEFAULT 0, status TEXT NOT NULL DEFAULT 'applied', message TEXT, created_at TEXT NOT NULL);
        CREATE TABLE app_settings (key TEXT PRIMARY KEY, value TEXT NOT NULL);
        CREATE TABLE watched_path_state (path TEXT PRIMARY KEY, volume_id INTEGER, file_id INTEGER, fingerprint TEXT, updated_at TEXT NOT NULL);
        INSERT INTO watched_folders VALUES ('f1', '/tmp/legacy', 1, 0, '2026-01-01');
        INSERT INTO rules VALUES ('r1', 'f1', 'legacy any', 1, 'any', 0, 0, '2026-01-01');
        INSERT INTO rules VALUES ('r2', 'f1', 'legacy none', 1, 'none', 0, 1, '2026-01-01');
        INSERT INTO conditions VALUES ('c1', 'r1', 'extension', 'is', 'pdf');
        INSERT INTO conditions VALUES ('c2', 'r1', 'extension', 'is', 'doc');
        INSERT INTO conditions VALUES ('c3', 'r2', 'name', 'contains', 'draft');
        PRAGMA user_version = 8;
    """)

    let db = try Database(path: path)
    let rules = try db.listRules(folderId: "f1")

    let anyRule = try #require(rules.first(where: { $0.id == "r1" }))
    // Conditions from before the case option existed decode as case-sensitive.
    #expect(anyRule.conditionGroups.flatMap(\.conditions).allSatisfy { $0.caseInsensitive == false })
    #expect(anyRule.conditionMatch == .any)
    #expect(anyRule.conditionGroups.count == 1)
    #expect(anyRule.conditionGroups[0].match == .any)
    #expect(anyRule.conditionGroups[0].conditions.map(\.value) == ["pdf", "doc"])

    // .none stays at the rule level; the migrated group evaluates .any and
    // the rule negates it — identical to the old flat semantics.
    let noneRule = try #require(rules.first(where: { $0.id == "r2" }))
    #expect(noneRule.conditionMatch == .none)
    #expect(noneRule.conditionGroups.count == 1)
    #expect(noneRule.conditionGroups[0].match == .any)
    #expect(noneRule.conditionGroups[0].conditions.map(\.value) == ["draft"])

    #expect(try db.userVersion() == Database.currentSchemaVersion)
}
}
