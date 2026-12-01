import Foundation

/// Decodes a JSON array element by element, skipping any element that fails.
///
/// The feed used to decode as [FeedPost], so one row the app didn't
/// understand failed the whole array and the feed went blank. That's why the
/// server only sends album posts (Story 49) to clients that ask with
/// include=album: builds 1.0–1.4 would have shown nothing. With this, a post
/// type added later is skipped instead.
struct LossyArray<Element: Decodable>: Decodable {
    let elements: [Element]

    init(from decoder: Decoder) throws {
        var container = try decoder.unkeyedContainer()
        var elements: [Element] = []
        while !container.isAtEnd {
            if let element = try? container.decode(Element.self) {
                elements.append(element)
            } else {
                // Step past the bad element. Feed rows are always objects, so
                // this succeeds; if it ever can't, stop rather than spin.
                guard (try? container.decode(Skipped.self)) != nil else { break }
            }
        }
        self.elements = elements
    }

    private struct Skipped: Decodable {}
}
