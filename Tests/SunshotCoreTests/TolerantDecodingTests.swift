import Foundation
import Testing

@testable import SunshotCore

/// Every nested value of `Project` decodes when its stored object lacks keys, so a field added to any model type
/// never needs a hand-written decoder to open files saved before it existed.
@Suite("Tolerant decoding")
struct TolerantDecodingTests {
    private func object(_ data: Data) throws -> [String: Any] {
        try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    @Test("[S7-AC2] each stored object with every key missing decodes to that field's default")
    func emptyNestedObjects() throws {
        let defaults = Project()
        let stored = try object(JSONEncoder().encode(defaults))
        for (key, value) in stored where value is [String: Any] {
            var partial = stored
            partial[key] = [String: Any]()
            let data = try JSONSerialization.data(withJSONObject: partial)
            let decoded = try JSONDecoder().decode(Project.self, from: data)
            #expect(decoded == defaults, "an empty \"\(key)\" object should decode to the default")
        }
    }

    @Test("[S7-AC2] a nested object missing one key keeps the stored values and defaults the rest")
    func oneMissingKey() throws {
        var project = Project()
        project.shadow.style = .hug
        project.shadow.intensity = .high
        project.shadow.offset = UnitOffset(x: 0.5, y: 0)
        project.border.radius = 90
        var stored = try object(JSONEncoder().encode(project))
        var shadow = try #require(stored["shadow"] as? [String: Any])
        shadow.removeValue(forKey: "offset")
        stored["shadow"] = shadow
        var border = try #require(stored["border"] as? [String: Any])
        border.removeValue(forKey: "style")
        stored["border"] = border
        let data = try JSONSerialization.data(withJSONObject: stored)
        let decoded = try JSONDecoder().decode(Project.self, from: data)
        #expect(decoded.shadow.style == .hug && decoded.shadow.intensity == .high)
        #expect(decoded.shadow.offset == Shadow().offset)
        #expect(decoded.border.radius == 90 && decoded.border.style == Border().style)
    }

    @Test("[S7-AC2] a default style saved before a field existed still opens")
    func defaultStyle() throws {
        var stored = try object(QuickStyle(project: Project()).encoded())
        var project = try #require(stored["project"] as? [String: Any])
        project["shadow"] = [String: Any]()
        stored["project"] = project
        let style = try QuickStyle.decode(JSONSerialization.data(withJSONObject: stored))
        #expect(style.project.shadow == Shadow())
    }
}
