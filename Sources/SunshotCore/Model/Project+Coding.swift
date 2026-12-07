import Foundation

/// Tolerant decoding: any missing key, at any depth (a document or default style from an older version), takes its
/// default, so adding a field to `Project` or to any of its nested values never breaks opening existing files and
/// needs no hand-written decoder. Encoding is synthesized from these keys.
extension Project {
    enum CodingKeys: String, CodingKey {
        case canvas, backdropSettings, padding, border, shadow, export, frame, tokens, annotationLayer, placement,
            animation, collage
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init()
        canvas = try Self.tolerant(container, .canvas, default: canvas)
        backdropSettings = try Self.tolerant(container, .backdropSettings, default: backdropSettings)
        let decodedPadding = try container.decodeIfPresent(Double.self, forKey: .padding) ?? padding
        padding = decodedPadding.isFinite ? min(max(decodedPadding, 0), SunshotDefaults.maxPadding) : padding
        border = try Self.tolerant(container, .border, default: border)
        shadow = try Self.tolerant(container, .shadow, default: shadow)
        export = try Self.tolerant(container, .export, default: export)
        frame = try Self.tolerant(container, .frame, default: frame)
        tokens = try Self.tolerant(container, .tokens, default: tokens)
        annotationLayer = try container.decodeIfPresent(AnnotationLayer.self, forKey: .annotationLayer)
        placement = try Self.tolerant(container, .placement, default: placement)
        animation = try? container.decodeIfPresent(AnimationTimeline.self, forKey: .animation)
        collage = try container.decodeIfPresent(String.self, forKey: .collage)
    }

    /// The stored value for `key` laid over `value` (see `JSONValue.merged(over:)`): keys the stored JSON lacks keep
    /// their defaults, so nested types need no hand-written tolerant decoder.
    private static func tolerant<T: Codable>(
        _ container: KeyedDecodingContainer<CodingKeys>, _ key: CodingKeys, default value: T
    ) throws -> T {
        guard let stored = try container.decodeIfPresent(JSONValue.self, forKey: key) else { return value }
        return try stored.decodeTolerantly(T.self, defaults: value)
    }
}
