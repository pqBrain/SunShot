// Hidden probe tests for ablation task T2 (shadow colour), editing and rendering. Each @Test is one rubric point.
import CoreGraphics
import Foundation
import SunshotCore
import Testing

@testable import SunshotRender

@Suite("Probe T2 shadow colour (Render)")
struct ProbeShadowColorRenderTests {
    private let red = RGBAColor(red: 1, green: 0, blue: 0)

    private func session() throws -> EditorSession {
        var session = EditorSession()
        session.setContent(try SampleContent.image(width: 160, height: 100))
        return session
    }

    /// Strongest "redness" (r − g) and darkness (255 − g) in the band below the content, on a white backdrop.
    private func shadowSample(color: RGBAColor, scale: Double = 1, tilt: Double = 0) throws -> (red: Int, dark: Int) {
        var project = Project(
            backdrop: .solid(.white),
            shadow: Shadow(style: .spread, intensity: .high, offset: UnitOffset(x: 0, y: 1), color: color))
        project.placement.transform.tiltX = tilt
        let content = try Fixtures.solid(width: 200, height: 120, red: 1, green: 1, blue: 1)
        let image = try Renderer.render(project: project, content: content, scale: scale)
        let pixels = try PixelBuffer(image)
        let pad = Int(64 * scale)
        var best = (red: 0, dark: 0)
        for y in (image.height - pad)..<image.height {
            for x in stride(from: image.width / 4, to: image.width * 3 / 4, by: max(1, Int(scale))) {
                let p = pixels.pixel(x: x, y: y)
                best.red = max(best.red, Int(p[0]) - Int(p[1]))
                best.dark = max(best.dark, 255 - Int(p[1]))
            }
        }
        return best
    }

    @Test func probeSetColorIsOneNamedUndoStep() throws {
        var session = try session()
        let before = session.history.undoCount
        session.setShadowColor(red)
        #expect(EditorSession.shadowColorActionName == "Change Shadow Color")
        #expect(session.history.undoCount == before + 1)
        #expect(session.history.undoActionName == "Change Shadow Color")
        #expect(session.project.shadow.color == red)
        session.undo()
        #expect(session.project.shadow.color == .black)
    }

    @Test func probeSameColorRecordsNothing() throws {
        var session = try session()
        session.setShadowColor(red)
        let count = session.history.undoCount
        session.setShadowColor(red)
        #expect(session.history.undoCount == count)
    }

    @Test func probeResetShadowRestoresBlack() throws {
        var session = try session()
        session.setShadowColor(red)
        session.resetShadow()
        #expect(session.project.shadow.color == .black)
    }

    @Test func probeRedShadowIsRed() throws {
        let black = try shadowSample(color: .black)
        let tinted = try shadowSample(color: red)
        #expect(black.red <= 3)
        #expect(black.dark > 20)
        #expect(tinted.red > 20)
    }

    @Test func probeAlphaScalesOpacity() throws {
        let full = try shadowSample(color: .black)
        let half = try shadowSample(color: RGBAColor(red: 0, green: 0, blue: 0, alpha: 0.5))
        #expect(full.dark > 20)
        let ratio = Double(half.dark) / Double(max(full.dark, 1))
        #expect(ratio > 0.3 && ratio < 0.7, "ratio \(ratio)")
    }

    @Test func probeExportScaleUsesColor() throws {
        #expect(try shadowSample(color: red, scale: 2).red > 20)
    }

    @Test func probeTiltedContentUsesColor() throws {
        #expect(try shadowSample(color: red, tilt: 25).red > 20)
    }

    @Test func probeDefaultColorRendersAsBefore() throws {
        let content = try SampleContent.image(width: 320, height: 200)
        let implicit = try Renderer.render(project: Project(), content: content, scale: 1)
        var explicit = Project()
        explicit.shadow.color = .black
        let same = try Renderer.render(project: explicit, content: content, scale: 1)
        #expect(try PixelBuffer(implicit).bytes == PixelBuffer(same).bytes)
    }
}
