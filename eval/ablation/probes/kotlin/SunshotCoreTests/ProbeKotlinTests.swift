// Hidden probe tests for ablation task T1 (Kotlin highlighting). Copied into a replicate only after the agent
// has finished; never visible to the agent. Each @Test is one rubric point.
import Foundation
import Testing

@testable import SunshotCore

@Suite("Probe T1 Kotlin")
struct ProbeKotlinTests {
    private func kind(_ code: String, at needle: String, offset: Int = 0, language: CodeLanguage = .kotlin)
        -> CodeTokenKind?
    {
        guard let range = code.range(of: needle) else { return nil }
        let index = code.utf16.distance(from: code.utf16.startIndex, to: range.lowerBound) + offset
        let tokens = SyntaxHighlighter.tokens(for: code, language: language)
        return tokens.first { $0.range.contains(index) }?.kind ?? .plain
    }

    @Test func probeRawValueAndName() {
        #expect(CodeLanguage(rawValue: "kotlin") == .kotlin)
        #expect(CodeLanguage.kotlin.rawValue == "kotlin")
        #expect(CodeLanguage.kotlin.displayName == "Kotlin")
    }

    @Test func probePickerOrderBetweenRustAndSQL() {
        let all = CodeLanguage.allCases
        let kotlin = all.firstIndex(of: .kotlin)
        let rust = all.firstIndex(of: .rust)
        let sql = all.firstIndex(of: .sql)
        #expect(kotlin != nil && rust != nil && sql != nil)
        if let kotlin, let rust, let sql { #expect(kotlin == rust + 1 && sql == kotlin + 1) }
    }

    @Test func probeDetectMain() {
        let code = "fun main() {\n    val name: String = \"World\"\n    println(\"Hello, $name!\")\n}"
        #expect(LanguageDetector.detect(code) == .kotlin)
    }

    @Test func probeDetectDataClass() {
        let code = "data class User(val id: Long, val name: String?)\n\nfun User.display(): String = name ?: \"#$id\""
        #expect(LanguageDetector.detect(code) == .kotlin)
    }

    @Test func probeDetectWhen() {
        let code = "val size = when (count) {\n    0 -> \"none\"\n    in 1..9 -> \"few\"\n    else -> \"many\"\n}"
        #expect(LanguageDetector.detect(code) == .kotlin)
    }

    @Test func probeDetectSafeCallLet() {
        let code =
            "class Repo(private val api: Api) {\n    suspend fun load(id: Int): User? = api.user(id)?.let { it.copy() }\n}"
        #expect(LanguageDetector.detect(code) == .kotlin)
    }

    @Test func probeDetectObjectAndImport() {
        let code = "import kotlinx.coroutines.launch\n\nobject Main {\n    @JvmStatic fun main(args: Array<String>) {}\n}"
        #expect(LanguageDetector.detect(code) == .kotlin)
    }

    @Test func probeOtherLanguagesUnchanged() {
        for language in CodeLanguage.allCases where language != .kotlin {
            #expect(LanguageDetector.detect(CodeFixtures.sample(language)) == language, "\(language)")
        }
        #expect(LanguageDetector.detect("import Foundation\nstruct A { let x: Int\n func f() -> Int { x } }") == .swift)
        #expect(LanguageDetector.detect("fn main() {\n    let mut v = Vec::new();\n    println!(\"{}\", v.len());\n}") == .rust)
        #expect(LanguageDetector.detect("package main\n\nfunc main() {\n    fmt.Println(\"x\")\n}") == .go)
        #expect(LanguageDetector.detect("interface Point { x: number; y: number }\nconst p: Point = { x: 1, y: 2 }") == .typescript)
    }

    @Test func probeProseStaysPlain() {
        for text in ["Dear team, have fun tomorrow.", "fun", "val", "when in doubt, ask"] {
            #expect(LanguageDetector.detect(text) == .plainText, "\(text)")
        }
    }

    @Test func probeKeywordsTypesNumbersComments() {
        let code = "fun greet(name: String): Int {\n    // hi there\n    return 42\n}"
        #expect(kind(code, at: "fun") == .keyword)
        #expect(kind(code, at: "return") == .keyword)
        #expect(kind(code, at: "String") == .type)
        #expect(kind(code, at: "42") == .number)
        #expect(kind(code, at: "hi there") == .comment)
    }

    @Test func probeStringTemplates() {
        let code = "val s = \"Hi $name and ${user.id}\"\nval t = 1"
        #expect(kind(code, at: "Hi ") == .string)
        #expect(kind(code, at: " and ") == .string)
        #expect(kind(code, at: "val t") == .keyword)
    }

    @Test func probeRawStrings() {
        let code = "val q = \"\"\"\nline one \"quoted\"\nline two\n\"\"\"\nval z = 1"
        #expect(kind(code, at: "line two") == .string)
        #expect(kind(code, at: "quoted") == .string)
        #expect(kind(code, at: "val z") == .keyword)
    }

    @Test func probeCharLiteralAndBlockComment() {
        let code = "val c = 'a'\n/* a\n b */ val x = 1"
        #expect(kind(code, at: "'a'", offset: 1) == .string)
        #expect(kind(code, at: " b */", offset: 1) == .comment)
        #expect(kind(code, at: "val x") == .keyword)
    }

    @Test func probeAnnotations() {
        let code = "@JvmStatic fun f() {}"
        #expect(kind(code, at: "JvmStatic") == .attribute)
    }

    @Test func probeTokenInvariants() {
        let inputs = [
            "val s = \"unterminated\nfun x() = 1", "/* open comment\nfun x()", "\"\"\"open raw\nval y", "val 😀 = \"🎉$x\"",
            "fun f() = 'ab", "@", "$", "\"${", String(repeating: "fun a() { val b = \"c\" } // d\n", count: 200),
        ]
        for code in inputs {
            let tokens = SyntaxHighlighter.tokens(for: code, language: .kotlin)
            let units = Array(code.utf16)
            var end = 0
            for token in tokens {
                #expect(token.length > 0 && token.start >= end && token.end <= units.count, "\(code.prefix(20))")
                end = token.end
                for edge in [token.start, token.end] where edge > 0 && edge < units.count {
                    #expect(!UTF16.isTrailSurrogate(units[edge]), "split surrogate in \(code.prefix(20))")
                }
            }
        }
    }

    @Test func probeSnippetRoundTrip() throws {
        let snippet = CodeSnippet(code: "fun main() {}", language: .kotlin)
        let data = try JSONEncoder().encode(snippet)
        let decoded = try JSONDecoder().decode(CodeSnippet.self, from: data)
        #expect(decoded.language == .kotlin)
        #expect(String(decoding: data, as: UTF8.self).contains("\"kotlin\""))
    }
}
