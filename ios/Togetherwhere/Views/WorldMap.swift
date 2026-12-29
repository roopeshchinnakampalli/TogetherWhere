import MapLibre
import SwiftUI

/// Something to show on the map. With a cover it's a picture on a pin, without one it's a dot.
struct MapPin: Identifiable, Equatable {
    let id: String
    let name: String
    let lat: Double
    let lon: Double
    var cover: Cover?
    var number: Int?
    var size: CGFloat = 54
    /// In the color of the trail
    var lead = false
    /// Shows the name under the pin
    var named = false

    /// For the short map on a closed iPhone Duo
    var smaller: MapPin {
        var pin = self
        pin.size *= 0.8
        return pin
    }
}

/// Our own map of the world. It's drawn from a file inside the app, so it works offline and tells nobody where you look.
struct WorldMap: UIViewRepresentable {
    var pins: [MapPin]
    /// How much of the map is covered by buttons and by the sheet. Pins are kept in between.
    var top: CGFloat = 0
    var bottom: CGFloat = 0
    var left: CGFloat = 0
    var right: CGFloat = 0
    /// How close to go when there is a single pin
    var zoom = 4.6
    var tap: (String) -> Void = { _ in }
    @Environment(\.colorScheme) private var scheme

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> MapCanvas {
        let map = MapCanvas(frame: .zero, styleURL: Self.style(scheme))
        map.delegate = context.coordinator
        map.logoView.isHidden = true   // the credits are on Your account
        map.attributionButton.isHidden = true
        map.compassView.isHidden = true
        map.isRotateEnabled = false
        map.isPitchEnabled = false
        map.minimumZoomLevel = 1
        map.maximumZoomLevel = 7.5
        map.automaticallyAdjustsContentInset = false
        map.backgroundColor = UIColor(Color.water)
        return map
    }

    func updateUIView(_ map: MapCanvas, context: Context) {
        let now = context.coordinator
        now.tap = tap
        if now.scheme != scheme {
            if now.scheme != nil { map.styleURL = Self.style(scheme) }
            now.scheme = scheme
            now.shown = nil
        }
        if now.shown != pins {
            map.removeAnnotations(map.annotations ?? [])
            map.addAnnotations(pins.map(PinPoint.init))
        }
        if now.shown != pins || now.top != top || now.bottom != bottom || now.left != left || now.right != right {
            (now.shown, now.top, now.bottom, now.left, now.right) = (pins, top, bottom, left, right)
            map.frameIt = { [pins, top, bottom, left, right, zoom] map in Self.frame(map, pins, UIEdgeInsets(top: top, left: left, bottom: bottom, right: right), zoom) }
        }
    }

    /// Moves the map so that every pin can be seen
    private static func frame(_ map: MLNMapView, _ pins: [MapPin], _ covered: UIEdgeInsets, _ zoom: Double) {
        guard map.bounds.height > covered.top + covered.bottom + 60, map.bounds.width > covered.left + covered.right + 120 else { return }
        map.contentInset = covered
        if let first = pins.first {
            let lats = pins.map(\.lat), lons = pins.map(\.lon)
            let low = CLLocationCoordinate2D(latitude: lats.min() ?? first.lat, longitude: lons.min() ?? first.lon)
            let high = CLLocationCoordinate2D(latitude: lats.max() ?? first.lat, longitude: lons.max() ?? first.lon)
            if low.latitude == high.latitude, low.longitude == high.longitude {
                map.setCenter(low, zoomLevel: zoom, animated: false)
            } else {
                // A pin stands above its spot, and its name hangs below it
                let room = UIEdgeInsets(top: (pins.map(\.size).max() ?? 54) + 28, left: 50, bottom: pins.contains(where: \.named) ? 36 : 12, right: 50)
                map.setVisibleCoordinateBounds(MLNCoordinateBounds(sw: low, ne: high), edgePadding: room, animated: false, completionHandler: nil)
                if map.zoomLevel > zoom { map.setZoomLevel(zoom, animated: false) }
            }
        } else {
            // Nothing to show yet: roughly where the person lives, judging by their time zone
            let lon = Double(TimeZone.current.secondsFromGMT()) / 240
            map.setCenter(CLLocationCoordinate2D(latitude: 39, longitude: lon), zoomLevel: 3.6, animated: false)
        }
    }

    /// The map's style with today's colors filled in. MapLibre wants it as a file.
    static func style(_ scheme: ColorScheme) -> URL? {
        guard let source = Bundle.main.url(forResource: "style", withExtension: "json"),
              let world = Bundle.main.url(forResource: "world", withExtension: "pmtiles"),
              var text = try? String(contentsOf: source, encoding: .utf8) else { return nil }
        let colors = MapColors.of(scheme)
        for (key, value) in ["{map}": "pmtiles://\(world.absoluteString)", "{water}": colors.water, "{shallows}": colors.shallows, "{land}": colors.land, "{line}": colors.line] {
            text = text.replacingOccurrences(of: key, with: value)
        }
        let file = URL.cachesDirectory.appending(path: scheme == .dark ? "map-dark.json" : "map-light.json")
        try? text.write(to: file, atomically: true, encoding: .utf8)
        return file
    }

    @MainActor final class Coordinator: NSObject, MLNMapViewDelegate {
        var tap: (String) -> Void = { _ in }
        var scheme: ColorScheme?
        var shown: [MapPin]?
        var top: CGFloat = -1
        var bottom: CGFloat = -1
        var left: CGFloat = -1
        var right: CGFloat = -1

        func mapView(_ mapView: MLNMapView, didFailToLoadImage imageName: String) -> UIImage? {
            imageName == "ridge" ? Self.ridge(MapColors.of(scheme ?? .light).ridge) : nil
        }

        /// Two small mountains
        private static func ridge(_ color: UInt32) -> UIImage {
            UIGraphicsImageRenderer(size: CGSize(width: 34, height: 22)).image { _ in
                UIColor(Color(color)).setFill()
                for (x, y, scale) in [(11.0, 11.0, 1.0), (23.0, 15.0, 0.75)] {
                    let peak = UIBezierPath()
                    peak.move(to: CGPoint(x: x - 9 * scale, y: y + 6 * scale))
                    peak.addLine(to: CGPoint(x: x, y: y - 7 * scale))
                    peak.addLine(to: CGPoint(x: x + 9 * scale, y: y + 6 * scale))
                    peak.fill()
                }
            }
        }

        func mapView(_ mapView: MLNMapView, viewFor annotation: MLNAnnotation) -> MLNAnnotationView? {
            guard let pin = (annotation as? PinPoint)?.pin else { return nil }
            let renderer = ImageRenderer(content: PinPicture(pin: pin).environment(\.colorScheme, scheme ?? .light))
            renderer.scale = mapView.traitCollection.displayScale
            let picture = UIImageView(image: renderer.uiImage)
            let view = MLNAnnotationView(annotation: annotation, reuseIdentifier: nil)
            view.frame = picture.bounds
            view.addSubview(picture)
            // The tip of a pin marks the spot. The picture has room for a shadow around it.
            if pin.cover != nil { view.centerOffset = CGVector(dx: 0, dy: picture.bounds.height / 2 - PinPicture.room - pin.size - 13) }
            // Where pins crowd each other, the northern one is in front so the next pin never covers its name.
            // Without names it's the southern one, so the number at the top of each pin stays in view.
            view.layer.zPosition = pin.named ? pin.lat : -pin.lat
            view.isAccessibilityElement = true
            view.accessibilityLabel = pin.name
            return view
        }

        func mapView(_ mapView: MLNMapView, didSelect annotation: MLNAnnotation) {
            mapView.deselectAnnotation(annotation, animated: false)
            if let id = (annotation as? PinPoint)?.pin.id { tap(id) }
        }
    }
}

final class MapCanvas: MLNMapView {
    private var framedFor = CGSize.zero
    /// Puts the pins in view. Runs now if the map has a size, and again whenever that changes.
    var frameIt: ((MLNMapView) -> Void)? { didSet { if bounds.height > 0 { frameIt?(self) } } }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard bounds.size != framedFor, bounds.height > 0 else { return }
        framedFor = bounds.size
        frameIt?(self)
    }
}

private final class PinPoint: MLNPointAnnotation {
    let pin: MapPin

    init(_ pin: MapPin) {
        self.pin = pin
        super.init()
        coordinate = CLLocationCoordinate2D(latitude: pin.lat, longitude: pin.lon)
        title = pin.name
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError("not used") }
}

/// What a pin looks like
struct PinPicture: View {
    static let room: CGFloat = 12
    static let nameTall: CGFloat = 24
    let pin: MapPin

    var body: some View {
        Group {
            if let cover = pin.cover {
                let color = pin.lead ? Color.trail : Color.pin
                VStack(spacing: -3) {
                    Picture(cover: cover).frame(width: pin.size, height: pin.size).clipShape(.circle)
                        .overlay { Circle().strokeBorder(color, lineWidth: 4) }
                    Path { path in
                        path.move(to: .zero)
                        path.addLine(to: CGPoint(x: 24, y: 0))
                        path.addLine(to: CGPoint(x: 12, y: 16))
                    }
                    .fill(color).frame(width: 24, height: 16).zIndex(-1)
                }
                .overlay(alignment: .topTrailing) {
                    if let number = pin.number {
                        Text("\(number)").font(.system(size: 15, weight: .bold)).foregroundStyle(Color.ink)
                            .frame(minWidth: 26, minHeight: 26).background(Color.card, in: .capsule).offset(x: 8, y: -6)
                    }
                }
                .background(alignment: .bottom) {
                    // Under the tip, outside the pin's own size
                    if pin.named {
                        Text(pin.name).font(.system(size: 14, weight: .semibold)).foregroundStyle(Color.ink).lineLimit(1).fixedSize()
                            .padding(.horizontal, 10).frame(height: Self.nameTall).background(Color.card, in: .capsule).offset(y: Self.nameTall + 4)
                    }
                }
                .padding(.bottom, pin.named ? Self.nameTall + 4 : 0).padding(.horizontal, pin.named ? 40 : 0)
            } else {
                Circle().fill(.white).strokeBorder(Color.trail, lineWidth: 5).frame(width: 18, height: 18)
            }
        }
        .compositingGroup().shadow(color: .black.opacity(0.3), radius: 4, y: 3)
        .padding(Self.room)
    }
}
