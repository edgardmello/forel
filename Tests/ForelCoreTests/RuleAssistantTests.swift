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

import Foundation
import Testing
@testable import ForelCore

/// Ask AI: writing a rule from a plain-language description, and explaining
/// a rule in plain words. Same service, same rule format and the same
/// tolerance for odd answers as Review with AI.
struct RuleAssistantTests {
    private let settings = AISettings(enabled: true, provider: .custom, baseURL: "http://localhost:11434/v1", model: "llama")

    private func sampleRule() -> Rule {
        var rule = Rule(folderId: "folder-1", name: "Invoices", enabled: true, conditionMatch: .all, recursionDepth: 0)
        rule.conditions = [
            Condition(ruleId: rule.id, kind: .extension_, operator: .is, value: "pdf"),
            Condition(ruleId: rule.id, kind: .name, operator: .contains, value: "invoice"),
        ]
        rule.actions = [
            Action(ruleId: rule.id, kind: .moveToFolder, params: .object([ActionParam.destination: .string("/Users/me/Invoices")]), position: 0),
            Action(ruleId: rule.id, kind: .upload, params: .object([ActionParam.uploadURL: .string("sftp://me:secret@host.test/in/")]), position: 1),
        ]
        return rule
    }

    private func answer(_ content: String) -> Data {
        let body: [String: Any] = ["choices": [["message": ["role": "assistant", "content": content]]]]
        return try! JSONSerialization.data(withJSONObject: body)
    }

    private func body(_ request: URLRequest) throws -> [String: Any] {
        try #require(request.httpBody.flatMap { try JSONSerialization.jsonObject(with: $0) as? [String: Any] })
    }

    private func messages(_ conversation: RuleReviewConversation) throws -> [[String: String]] {
        try #require(try body(RuleReviewer.request(for: conversation, settings: settings, apiKey: "k"))["messages"] as? [[String: String]])
    }

    // MARK: Create a Rule

    @Test func authorPromptListsTheCatalogAndSendsTheDescriptionWithTheFolder() throws {
        let prompt = RuleReviewer.authorSystemPrompt(language: "Portuguese", macOSVersion: "26.0")
        for kind in RuleSchema.conditionKinds {
            #expect(prompt.contains("- \(kind.rawValue) ("), "missing condition \(kind.rawValue)")
        }
        for kind in RuleSchema.actionKinds {
            #expect(prompt.contains("- \(kind.rawValue) ("), "missing action \(kind.rawValue)")
        }
        #expect(prompt.contains("\"caseInsensitive\": true"))
        #expect(prompt.contains("Write the name and the explanation in Portuguese"))
        #expect(prompt.contains("Never add actions that delete, run scripts or upload unless the user asked"))

        let rule = sampleRule()
        let message = try RuleReviewer.authorUserMessage(
            request: "  Put screenshots in a Screenshots folder  ", folderPath: "/Users/me/Downloads", otherRules: [rule]
        )
        #expect(message.contains("Watched folder: /Users/me/Downloads"))
        #expect(message.contains("What I want: Put screenshots in a Screenshots folder"))
        #expect(message.contains("\"name\" : \"Invoices\""))
        #expect(!message.contains("secret@"))

        #expect(throws: ScriptGenerationError.self) {
            try RuleReviewer.authorUserMessage(request: "   ", folderPath: nil, otherRules: [])
        }

        let conversation = try RuleReviewer.authorConversation(request: "Tidy screenshots", folderPath: nil, otherRules: [], language: "English", macOSVersion: "26.0")
        #expect(conversation.mode == .author)
        let sent = try messages(conversation)
        #expect(sent[0]["content"]?.contains("You write file-automation rules for Forel from a plain-language description") == true)
        #expect(sent[1]["content"]?.contains("What I want: Tidy screenshots") == true)
    }

    @Test func authoredRuleIsANewDisabledRuleOfTheFolderWithTheCaseOption() throws {
        let content = """
        {"rule": {"name": "Screenshots", "enabled": true, "conditionMatch": "all", "recursionDepth": 0,
           "conditionGroups": [{"match": "all", "conditions": [
             {"kind": "name", "operator": "contains", "value": "CleanShot", "caseInsensitive": true}]},
             {"match": "any", "conditions": [{"kind": "extension", "operator": "is", "value": "PNG", "caseInsensitive": true}]}],
           "actions": [{"kind": "sort_into_subfolder", "params": {"subfolder": "Screenshots/{year}/{month}/{day}"}}]},
         "explanation": "Capturas vão para pastas por data."}
        """
        let written = try RuleReviewer.author(fromResponse: answer(content), statusCode: 200, folderId: "folder-2")
        let rule = written.rule
        #expect(written.explanation == "Capturas vão para pastas por data.")
        #expect(rule.folderId == "folder-2")
        #expect(rule.name == "Screenshots")
        // Whatever the service says, a new rule never starts running by itself.
        #expect(!rule.enabled)
        #expect(rule.id != sampleRule().id)
        #expect(rule.conditionMatch == .all)
        #expect(rule.recursionDepth == 0)
        #expect(rule.conditionGroups.map(\.match) == [.all, .any])
        #expect(rule.conditions.map(\.kind) == [.name, .extension_])
        // Only a kind that can choose to ignore case keeps the option.
        #expect(rule.conditions[0].caseInsensitive)
        #expect(!rule.conditions[1].caseInsensitive)
        #expect(rule.conditions.allSatisfy { $0.ruleId == rule.id })
        #expect(rule.actions.map(\.kind) == [.sortIntoSubfolder])
        #expect(rule.actions[0].params[ActionParam.subfolder]?.stringValue == "Screenshots/{year}/{month}/{day}")

        // Without a name it is still a rule, and a null scope means every subfolder.
        let unnamed = try RuleReviewer.author(fromContent: #"{"rule": {"recursionDepth": null, "conditionGroups": [], "actions": [{"kind": "move_to_trash"}]}}"#, folderId: "folder-2")
        #expect(unnamed.rule.name == "New Rule")
        #expect(unnamed.rule.recursionDepth == nil)
        #expect(unnamed.rule.conditionGroups.count == 1)
        #expect(unnamed.explanation == nil)
    }

    @Test func authoredRuleWithSomethingForelDoesntHaveIsExplained() {
        #expect(throws: RuleEditError.self) {
            try RuleReviewer.author(fromContent: #"{"rule": {"actions": [{"kind": "explode", "params": {}}]}}"#, folderId: "f")
        }
        #expect(throws: RuleEditError.self) {
            try RuleReviewer.author(fromContent: #"{"rule": {"conditionGroups": [{"match": "all", "conditions": [{"kind": "name", "operator": "contains", "value": "x"}]}], "actions": []}}"#, folderId: "f")
        }
        #expect(throws: ScriptGenerationError.self) {
            try RuleReviewer.author(fromContent: #"{"explanation": "No rule here."}"#, folderId: "f")
        }
    }

    // MARK: Explain a Rule

    @Test func explainPromptBansJargonAndWritesInTheUsersLanguage() throws {
        let prompt = RuleReviewer.explainSystemPrompt(language: "Portuguese", macOSVersion: "26.0")
        #expect(prompt.contains("never mention kinds, operators, params, JSON, tokens or rule mechanics by name"))
        #expect(prompt.contains("\"watchOut\""))
        #expect(prompt.contains("Write everything in Portuguese"))

        let rule = sampleRule()
        let message = try RuleReviewer.explainUserMessage(rule: rule, folderPath: "/Users/me/Downloads", otherRules: [rule, rule])
        #expect(message.contains("Rule to explain:"))
        #expect(message.contains("Watched folder: /Users/me/Downloads"))
        // The rule itself isn't repeated as a sibling, and passwords never leave.
        #expect(message.components(separatedBy: "\"name\" : \"Invoices\"").count == 2)
        #expect(!message.contains("secret@"))

        let conversation = try RuleReviewer.explainConversation(rule: rule, folderPath: nil, otherRules: [], language: "English", macOSVersion: "26.0")
        #expect(conversation.mode == .explain)
        let sent = try messages(conversation)
        #expect(sent[0]["content"]?.contains("You explain file-automation rules for Forel to the person who owns them") == true)
        #expect(sent[1]["content"]?.contains("Rule to explain:") == true)
    }

    @Test func walkthroughReadsStepsInPlainWordsAndToleratesMissingFields() throws {
        let content = """
        {"headline": "Screenshots are sorted into folders by date.",
         "when": "Whenever a file lands in Downloads, subfolders included.",
         "checks": [{"title": "Name contains CleanShot", "detail": "No matter if it's written in capitals."},
                    {"detail": "Only images."}],
         "does": [{"title": "Move into Screenshots/2026/12/01", "detail": "A folder per day, inside the Screenshots folder."}],
         "watchOut": ["Files already there are not touched.", " "]}
        """
        let walkthrough = try RuleReviewer.explain(fromResponse: answer(content), statusCode: 200)
        #expect(walkthrough.headline == "Screenshots are sorted into folders by date.")
        #expect(walkthrough.when == "Whenever a file lands in Downloads, subfolders included.")
        #expect(walkthrough.checks.map(\.id) == [0, 1])
        #expect(walkthrough.checks.map(\.title) == ["Name contains CleanShot", "Only images."])
        #expect(walkthrough.checks[0].detail == "No matter if it's written in capitals.")
        #expect(walkthrough.checks[1].detail.isEmpty)
        #expect(walkthrough.does.count == 1)
        #expect(walkthrough.does[0].detail == "A folder per day, inside the Screenshots folder.")
        #expect(walkthrough.watchOut == ["Files already there are not touched."])

        // Every field is optional, and the keys have common synonyms.
        let sparse = try RuleReviewer.explain(fromContent: #"{"summary": "Tags PDFs.", "when": null, "conditions": [], "actions": [{"title": "Add the PDF tag"}], "risks": "None really."}"#)
        #expect(sparse.headline == "Tags PDFs.")
        #expect(sparse.when == nil)
        #expect(sparse.checks.isEmpty)
        #expect(sparse.does.map(\.title) == ["Add the PDF tag"])
        #expect(sparse.watchOut == ["None really."])

        #expect(throws: ScriptGenerationError.self) {
            try RuleReviewer.explain(fromContent: #"{"when": null, "checks": [], "does": [], "watchOut": []}"#)
        }
        #expect(throws: ScriptGenerationError.self) {
            try RuleReviewer.explain(fromResponse: answer("The rule moves files."), statusCode: 200)
        }
        #expect(throws: ScriptGenerationError.self) {
            try RuleReviewer.explain(fromResponse: Data(#"{"error":{"message":"Invalid key"}}"#.utf8), statusCode: 401)
        }
    }

    // MARK: Replies

    @Test func repliesAreReadInTheConversationsMode() throws {
        let rule = sampleRule()
        let authored = try RuleReviewer.parseReply(#"{"rule": {"name": "PDFs", "actions": [{"kind": "add_tag", "params": {"tags": ["PDF"]}}]}, "explanation": "Feito."}"#, mode: .author, rule: rule)
        guard case .edit(let written) = authored else { Issue.record("expected an edit"); return }
        #expect(written.rule.folderId == rule.folderId)
        #expect(!written.rule.enabled)
        #expect(written.rule.actions.map(\.kind) == [.addTag])

        let explained = try RuleReviewer.parseReply(#"{"headline": "Files are tagged.", "does": [{"title": "Add a tag", "detail": "Every file gets the PDF tag."}]}"#, mode: .explain, rule: rule)
        guard case .explain(let walkthrough) = explained else { Issue.record("expected a walkthrough"); return }
        #expect(walkthrough.headline == "Files are tagged.")
        #expect(walkthrough.does.map(\.title) == ["Add a tag"])

        let authoring = RuleReviewer.feedbackMessage("Only PNG files", mode: .author)
        #expect(authoring.contains("My reply about the rule you wrote: Only PNG files"))
        #expect(authoring.contains("complete rule (with its name)"))
        let explaining = RuleReviewer.feedbackMessage("What about old files?", mode: .explain)
        #expect(explaining.contains("My question about your explanation: What about old files?"))
        #expect(explaining.contains("headline, when, checks, does, watchOut"))

        // A reply keeps the earlier exchange, so the service keeps the context.
        let conversation = try RuleReviewer.authorConversation(request: "Tidy screenshots", folderPath: nil, otherRules: [])
        let next = try RuleReviewer.appending("Only PNG files", to: conversation)
        #expect(next.messages.map(\.role) == ["system", "user", "user"])
        #expect(next.estimatedTokens > conversation.estimatedTokens)
    }

    // MARK: Rule format

    @Test func theCompactRuleFormatCarriesTheCaseOptionOnlyWhenOn() throws {
        var rule = sampleRule()
        #expect(!RuleReviewer.json(for: rule).contains("caseInsensitive"))
        rule.conditions[1].caseInsensitive = true
        let json = RuleReviewer.json(for: rule)
        #expect(json.components(separatedBy: "\"caseInsensitive\" : true").count == 2)

        // A rewrite keeps the option the service set, and never adds it to a kind that can't use it.
        let object = try #require(try JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any])
        let groups = try #require(object["conditionGroups"] as? [[String: Any]])
        let conditions = try #require(groups[0]["conditions"] as? [[String: Any]])
        var changed = conditions
        changed[0]["caseInsensitive"] = true
        changed[1]["caseInsensitive"] = true
        var changedGroups = groups
        changedGroups[0]["conditions"] = changed
        var changedObject = object
        changedObject["conditionGroups"] = changedGroups
        let content = String(decoding: try JSONSerialization.data(withJSONObject: ["rule": changedObject]), as: UTF8.self)
        let edit = try RuleReviewer.edit(fromContent: content, rule: rule, requireChange: false)
        #expect(!edit.rule.conditions[0].caseInsensitive)
        #expect(edit.rule.conditions[1].caseInsensitive)
    }
}
