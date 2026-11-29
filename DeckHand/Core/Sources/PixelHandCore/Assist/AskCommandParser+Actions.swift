//
//  AskCommandParser+Actions.swift
//  PixelHandCore
//
//  Ask creates Actions (08-Deck-Rethink §6): "make a key that copies the
//  page link and opens it in Incognito" becomes a draft Action the person
//  reviews before saving. A request that matches a ready-made Action
//  (`ActionRecipes`) uses its steps; anything else is planned clause by
//  clause like any request, with third-person verbs ("opens", "copies")
//  read as commands. "ask me for the folder name" adds an "Ask me" step,
//  and "type it" types the answer.
//

import Foundation

extension AskCommandParser {
    // MARK: Draft requests

    /// The part after "make a key that", or `nil` when the request doesn't
    /// ask for a key or an Action. Keeps the person's case.
    public static func draftBody(_ request: String) -> String? {
        let text = request.trimmingCharacters(in: .whitespacesAndNewlines)
        let lower = text.lowercased().replacingOccurrences(of: "’", with: "'")
        var index = lower.startIndex
        func eat(_ options: [String]) -> Bool {
            for option in options.sorted(by: { $0.count > $1.count }) where lower[index...].hasPrefix(option) {
                index = lower.index(index, offsetBy: option.count)
                return true
            }
            return false
        }
        _ = eat(["please ", "can you ", "could you "])
        guard eat(["make ", "create ", "add ", "build ", "set up ", "give me "]) else { return nil }
        _ = eat(["me "])
        guard eat(["a new ", "an ", "a ", "new "]) else { return nil }
        guard eat(["deck key ", "key ", "button ", "action ", "macro "]) else { return nil }
        guard eat(["that will ", "that can ", "that ", "which ", "to ", "for ", "so it ", "so that it "]) else { return nil }
        let body = String(text[index...]).trimmingCharacters(in: .whitespacesAndNewlines)
        return body.isEmpty ? nil : body
    }

    /// "opens it in Incognito and copies" → "open it in Incognito and
    /// copy": the first verb of each clause, made a command.
    static func imperative(_ body: String) -> String {
        var words = body.split(separator: " ", omittingEmptySubsequences: false).map(String.init)
        var clauseStart = true
        for i in words.indices {
            let bare = words[i].lowercased().trimmingCharacters(in: .punctuationCharacters)
            if clauseStart, let base = commandVerbs[bare] {
                words[i] = base
            }
            clauseStart = ["and", "then", "&"].contains(bare) || words[i].hasSuffix(",")
        }
        return words.joined(separator: " ")
    }

    static let commandVerbs: [String: String] = {
        var table: [String: String] = [:]
        for verb in ["open", "launch", "start", "switch", "go", "press", "hit", "type", "write", "make", "run", "wait",
                     "ask", "paste", "copy", "quit", "close", "take", "play", "pause", "lock", "show", "search",
                     "reload", "refresh", "select", "zoom", "mute", "save", "print", "find", "hide", "reopen", "focus",
                     "enter", "send", "skip", "jump", "create", "add", "bring", "move", "clear", "list", "join"] {
            let s: String
            if verb.hasSuffix("y"), !verb.hasSuffix("ay") { s = String(verb.dropLast()) + "ies" }
            else if ["s", "x", "ch", "sh"].contains(where: { verb.hasSuffix($0) }) || verb == "go" { s = verb + "es" }
            else { s = verb + "s" }
            table[s] = verb
        }
        return table
    }()

    /// The plan for a "make a key that …" request: a ready-made Action
    /// when one matches, else the body planned as a request. Marked as a
    /// draft (`AskPlan.isDraft`): Ask offers Save as key first.
    func draftPlan(request: String, body: String) -> AskPlan {
        if let recipe = ActionRecipes.match(body, apps: catalog) {
            let steps = recipe.steps.map(AskStep.init(sequenceStep:))
            let where_ = recipe.bundleID == nil ? "Mac" : recipe.appName
            return AskPlan(request: request, steps: steps,
                           notes: ["From the Action library: \(where_) · \(recipe.title)."],
                           source: .parser, intent: .makeKey)
        }
        var plan = self.plan(Self.imperative(body))
        plan.request = request
        plan.intent = .makeKey
        return plan
    }

    // MARK: "Ask me" and its answer

    /// "ask me for the folder name" → "Folder name"; "ask which chat" →
    /// "Which chat?". `nil` when the clause isn't a question step.
    public static func askPrompt(_ clause: String) -> String? {
        guard let rest = dropVerb(clause, ["ask me for", "ask me", "ask for", "ask"]) else { return nil }
        var prompt = rest.trimmingCharacters(in: .whitespaces)
        for article in ["the ", "a ", "an ", "my "] where prompt.hasPrefix(article) { prompt = String(prompt.dropFirst(article.count)) }
        guard !prompt.isEmpty else { return nil }
        let question = ["which", "what", "who", "where", "when", "how"].contains { prompt.hasPrefix($0 + " ") || prompt == $0 }
        prompt = prompt.prefix(1).uppercased() + prompt.dropFirst()
        if question, !prompt.hasSuffix("?") { prompt += "?" }
        prompt = String(prompt.prefix(AskMeStep.maxPromptLength))
        return AskMeStep.isPrompt(prompt) ? prompt : nil
    }

    /// "type it", "type the answer", "enter my answer": types the answer.
    static func typesAnswer(_ segment: String) -> Bool {
        let t = clean(segment)
        let verbs = ["type", "enter", "write", "paste in", "fill in"]
        let objects = ["it", "that", "the answer", "my answer", "the name", "the reply", "them", "the text", "what i said", "answer"]
        return verbs.contains { verb in objects.contains { t == verb + " " + $0 } } || t == "type"
    }
}

extension AskStep {
    /// The Ask step for a sequence step (typed text stays typed text).
    public init(sequenceStep: SequenceStep) {
        switch sequenceStep {
        case let .run(.typeText(text)): self = .typeText(text)
        case let .run(action): self = .action(action)
        case let .delay(ms): self = .delay(milliseconds: ms)
        case let .ask(prompt): self = .ask(prompt: prompt)
        }
    }
}

// MARK: - Matching a request to the library

extension ActionRecipes {
    /// The ready-made Action `text` describes best, or `nil`. Every word
    /// of the recipe's title must be there (all but one of 4 or more), and an app named in
    /// the text limits the choice to that app's Actions.
    public static func match(_ text: String, apps: AskAppCatalog = AskAppCatalog()) -> ActionRecipe? {
        let stems = Set(words(text).map(stem))
        guard !stems.isEmpty else { return nil }
        let lower = text.lowercased()
        let named = all.filter { recipe in
            recipe.bundleID != nil && lower.range(of: "\\b" + NSRegularExpression.escapedPattern(for: recipe.appName.lowercased()) + "\\b", options: .regularExpression) != nil
        }
        let namedApps = Set(named.compactMap(\.bundleID))
        let pool = namedApps.isEmpty ? all : all.filter { $0.bundleID.map(namedApps.contains) ?? false }

        var best: (score: Double, recipe: ActionRecipe)?
        for recipe in pool {
            let title = Set(words(recipe.title).map(stem))
            guard !title.isEmpty else { continue }
            let hit = title.intersection(stems).count
            let fraction = Double(hit) / Double(title.count)
            guard fraction >= 0.99 || (title.count >= 4 && title.count - hit == 1) else { continue }
            let described = title.union(words(recipe.detail).map(stem))
            let coverage = Double(stems.intersection(described).count) / Double(stems.count)
            guard coverage >= 0.34 else { continue }
            let score = fraction * 10 + coverage * 5
            if best == nil || score > best!.score { best = (score, recipe) }
        }
        return best?.recipe
    }

    static let stopWords: Set<String> = ["a", "an", "the", "in", "to", "and", "of", "for", "it", "on", "my", "me", "then", "with", "that", "this", "is", "you're", "your", "you", "what", "so", "up", "at"]

    static func words(_ s: String) -> [String] {
        PaletteSearch.normalize(s)
            .split(whereSeparator: { !($0.isLetter || $0.isNumber || $0 == "'") })
            .map(String.init)
            .filter { !stopWords.contains($0) }
    }

    /// A rough stem: "copies" → "copy", "opens" → "open", "reopen" →
    /// "open", "incognito" → "incog".
    static func stem(_ word: String) -> String {
        var w = word
        if w.hasSuffix("ies"), w.count > 4 { w = String(w.dropLast(3)) + "y" }
        else if w.hasSuffix("es"), ["ss", "x", "ch", "sh"].contains(where: { String(w.dropLast(2)).hasSuffix($0) }) { w = String(w.dropLast(2)) }
        else if w.hasSuffix("s"), !w.hasSuffix("ss"), w.count > 3 { w = String(w.dropLast()) }
        if w.hasPrefix("re"), w.count > 5 { w = String(w.dropFirst(2)) }
        return String(w.prefix(5))
    }
}
