// Hidden probe tests for ablation task T2 (shadow colour), model side. Each @Test is one rubric point.
import Foundation
import Testing

@testable import SunshotCore

@Suite("Probe T2 shadow colour (Core)")
struct ProbeShadowColorCoreTests {
    private let red = RGBAColor(red: 1, green: 0, blue: 0)

    /// Project JSON with the shadow's `color` key removed, as written before the change.
    private func legacyProjectJSON(shadowStyle: ShadowStyle) throws -> Data {
        var project = Project()
        project.shadow.style = shadowStyle
        project.shadow.intensity = .high
        let data = try JSONEncoder().encode(project)
        guard var object = try JSONSerialization.jsonObject(with: data) as? [String: Any],
            var shadow = object["shadow"] as? [String: Any]
        else { throw CocoaError(.coderReadCorrupt) }
        shadow.removeValue(forKey: "color")
        object["shadow"] = shadow
        return try JSONSerialization.data(withJSONObject: object)
    }

    @Test func probeDefaultIsBlack() {
        #expect(Shadow().color == .black)
        #expect(Project().shadow.color == .black)
    }

    @Test func probeInitTakesColor() {
        let shadow = Shadow(style: .spread, intensity: .high, offset: .zero, color: red)
        #expect(shadow.color == red)
        #expect(shadow.style == .spread && shadow.intensity == .high)
    }

    @Test func probeProjectRoundTrip() throws {
        var project = Project()
        project.shadow.color = RGBAColor(red: 0.2, green: 0.4, blue: 0.9, alpha: 0.5)
        let decoded = try JSONDecoder().decode(Project.self, from: JSONEncoder().encode(project))
        #expect(decoded.shadow.color == project.shadow.color)
        #expect(decoded == project)
    }

    @Test func probeLegacyProjectOpensBlack() throws {
        let decoded = try JSONDecoder().decode(Project.self, from: legacyProjectJSON(shadowStyle: .hug))
        #expect(decoded.shadow.color == .black)
        #expect(decoded.shadow.style == .hug)
        #expect(decoded.shadow.intensity == .high)
    }

    @Test func probeLegacyDefaultStyleOpensBlack() throws {
        let project = try JSONDecoder().decode(Project.self, from: legacyProjectJSON(shadowStyle: .spread))
        let style = QuickStyle(project: project)
        let data = try style.encoded()
        guard var object = try JSONSerialization.jsonObject(with: data) as? [String: Any],
            var stored = object["project"] as? [String: Any], var shadow = stored["shadow"] as? [String: Any]
        else { throw CocoaError(.coderReadCorrupt) }
        shadow.removeValue(forKey: "color")
        stored["shadow"] = shadow
        object["project"] = stored
        let decoded = try QuickStyle.decode(JSONSerialization.data(withJSONObject: object))
        #expect(decoded.project.shadow.color == .black)
        #expect(decoded.project.shadow.style == .spread)
    }

    @Test func probeDefaultStyleKeepsColor() throws {
        var project = Project()
        project.shadow.color = red
        let decoded = try QuickStyle.decode(QuickStyle(project: project).encoded())
        #expect(decoded.project.shadow.color == red)
    }
}
