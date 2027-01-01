import SwiftUI

enum Cover: String, CaseIterable, Identifiable {
    case beach, city, mountains, island, snow, camping, roadTrip = "road_trip", lake, desert, countryside

    var id: String { rawValue }
    var label: String { self == .roadTrip ? "Road trip" : rawValue.capitalized }
    var image: String { "cover_\(rawValue)" }
    static func of(_ key: String?) -> Cover { key.flatMap(Cover.init) ?? .countryside }
}

/// A picture that fills whatever space it's given without changing the layout.
struct Picture: View {
    let cover: Cover

    var body: some View {
        Color.clear
            .overlay { Image(cover.image).resizable().scaledToFill() }
            .clipped()
            .accessibilityHidden(true)
    }
}
