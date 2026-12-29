//
//  PlaceMapPicker.swift
//  Choose a place without being there (docs/release-2.2.0.md §3): search for
//  an address or move the map, then set a size. The app's only MapKit code.
//  Apple Maps loads the area shown and gets what is searched for, only when
//  Search is tapped; the page says so. Never reads or shows where you are, and
//  keeps nothing: the centre and size go back to the place editor.
//

import MapKit
import SwiftUI

struct PlaceMapChoice: Equatable {
    var centre: PlaceCentre
    var radius: Int
    /// The found place's name, offered only when the place has none yet.
    var suggestedName: String?
}

/// The size, shared by the place editor and the map: only the listed sizes.
struct PlaceSizeSlider: View {
    @AppAccent private var accent
    @Environment(\.locale) private var locale
    @Binding var radius: Int

    private var words: String {
        ConditionalText.radius(radius, locale: locale) + " · " + tr(PlaceChoices.sizeWordsKey(radius))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: DemoraSpace.xs) {
            Text(words)
                .demoraType(.body)
                .foregroundStyle(Ink.ink)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityHidden(true)
            Slider(value: Binding(
                get: { Double(PlaceChoices.sizeIndex(radius)) },
                set: { radius = PlaceChoices.sizes[min(max(0, Int($0.rounded())), PlaceChoices.sizes.count - 1)] }
            ), in: 0...Double(PlaceChoices.sizes.count - 1), step: 1)
                .tint(accent)
                .frame(minHeight: 44)
                .accessibilityLabel(tr("Size"))
                .accessibilityValue(words)
        }
    }
}

struct PlaceMapPicker: View {
    @AppAccent private var accent
    @Environment(\.dismiss) private var dismiss
    let onDone: (PlaceMapChoice) -> Void

    @State private var query = ""
    @State private var searching = false
    @State private var results: [PlaceMapFound] = []
    @State private var problemKey: String?
    @State private var radius: Int
    @State private var centre: PlaceCentre?
    /// The circle's width on screen; tiny while a whole country shows.
    @State private var circleWidth: CGFloat = 0
    /// Where the map should go next; a new token moves it once.
    @State private var target: PlaceMapTarget?
    /// The search result last chosen; its name is offered only while the
    /// middle of the map is still on it.
    @State private var found: PlaceMapFound?
    @State private var search: Task<Void, Never>?
    @FocusState private var typing: Bool

    init(centre: PlaceCentre?, radius: Int, onDone: @escaping (PlaceMapChoice) -> Void) {
        self.onDone = onDone
        _radius = State(initialValue: radius)
        _centre = State(initialValue: centre)
        _target = State(initialValue: centre.map { PlaceMapTarget(centre: $0, radius: radius) })
    }

    private var foundName: String? {
        guard let found, let centre, found.isAt(centre, radius: radius) else { return nil }
        return String(found.name.prefix(80))
    }

    /// Zoomed out too far, the centre would be a guess.
    private var canUse: Bool { centre != nil && circleWidth >= PlaceMapTarget.smallestCircle }

    var body: some View {
        GeometryReader { space in
            ScrollView {
                VStack(alignment: .leading, spacing: DemoraSpace.m) {
                    Text(tr("Choose on a map"))
                        .demoraType(.hero)
                        .foregroundStyle(Ink.ink)
                        .accessibilityAddTraits(.isHeader)
                    searchField
                    if !results.isEmpty { resultList }
                    if let problemKey { EditorNote(text: tr(problemKey), warning: true) }
                    map.frame(height: max(220, space.size.height - 440))
                    PlaceSizeSlider(radius: $radius)
                    EditorNote(text: tr("Apple Maps loads this area and gets what you search for."))
                    if !canUse { EditorNote(text: tr("Search, or zoom in until you see the circle.")) }
                    Button(tr("Use this place")) {
                        guard canUse, let centre else { return }
                        onDone(PlaceMapChoice(centre: centre, radius: radius, suggestedName: foundName))
                        dismiss()
                    }
                    .buttonStyle(DemoraPrimaryButtonStyle())
                    .disabled(!canUse)
                    Button(tr("Cancel")) { dismiss() }
                        .buttonStyle(.plain)
                        .font(DemoraType.button)
                        .foregroundStyle(accent)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .padding(DemoraSpace.xl)
                .frame(maxWidth: DemoraSpace.maxContentWidth)
                .frame(maxWidth: .infinity)
            }
        }
        .background(Ink.cardRaised.ignoresSafeArea())
        .presentationDetents([.large])
        .onChange(of: radius) { value in
            // Keep the circle in view as it grows; leave a country view alone.
            guard canUse, let centre else { return }
            target = PlaceMapTarget(centre: centre, radius: value)
        }
        .onDisappear { search?.cancel() }
    }

    private var searchField: some View {
        HStack(spacing: DemoraSpace.s) {
            Image(systemName: "magnifyingglass").foregroundStyle(Ink.inkSoft).accessibilityHidden(true)
            TextField(tr("Search an address or place"), text: $query)
                .demoraType(.body)
                .submitLabel(.search)
                .autocorrectionDisabled()
                .focused($typing)
                .onSubmit(find)
            if searching {
                ProgressView()
            } else if !query.isEmpty {
                Button { query = ""; results = []; problemKey = nil } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(Ink.inkSoft)
                        .frame(width: 44, height: 44).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(tr("Clear"))
            }
        }
        .padding(.leading, DemoraSpace.s)
        .padding(.trailing, DemoraSpace.xxs)
        .frame(minHeight: 48)
        .background(RoundedRectangle(cornerRadius: 12).fill(Ink.paper))
    }

    private var resultList: some View {
        VStack(spacing: 0) {
            ForEach(results) { found in
                Button { choose(found) } label: {
                    VStack(alignment: .leading, spacing: DemoraSpace.xxs) {
                        Text(found.name).demoraType(.body).foregroundStyle(Ink.ink)
                        if !found.address.isEmpty {
                            Text(found.address).demoraType(.meta).foregroundStyle(Ink.inkSoft)
                        }
                    }
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.vertical, DemoraSpace.xs)
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityElement(children: .combine)
                if found.id != results.last?.id {
                    Rectangle().fill(Ink.hairline).frame(height: 1).accessibilityHidden(true)
                }
            }
        }
        .padding(.horizontal, DemoraSpace.s)
        .background(RoundedRectangle(cornerRadius: 12).fill(Ink.paper))
    }

    private var map: some View {
        PlaceMap(target: target, radius: radius) { newCentre, width in
            centre = newCentre
            circleWidth = width
        }
        .overlay {
            ZStack {
                Circle().fill(accent.opacity(0.16))
                Circle().strokeBorder(accent, lineWidth: 1.5)
            }
            .frame(width: circleWidth, height: circleWidth)
            .allowsHitTesting(false)
        }
        .overlay {
            Circle().fill(accent).frame(width: 10, height: 10)
                .overlay(Circle().strokeBorder(Ink.cardRaised, lineWidth: 2))
                .allowsHitTesting(false)
        }
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(tr("Map"))
        .accessibilityValue(foundName ?? "")
    }

    /// Only when the user taps Search: one request with the typed words.
    private func find() {
        let words = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !words.isEmpty else { return }
        search?.cancel()
        problemKey = nil
        results = []
        searching = true
        search = Task { @MainActor in
            let request = MKLocalSearch.Request()
            request.naturalLanguageQuery = words
            let answer = try? await MKLocalSearch(request: request).start()
            guard !Task.isCancelled else { return }
            searching = false
            guard let answer else {
                problemKey = "Couldn't find that. Check the words or your connection."
                return
            }
            results = answer.mapItems.prefix(5).compactMap { item in
                let point = item.placemark.coordinate
                guard CLLocationCoordinate2DIsValid(point) else { return nil }
                let address = item.placemark.title ?? ""
                return PlaceMapFound(name: item.name ?? address, address: address == item.name ? "" : address,
                                     centre: PlaceCentre(latitude: LocationTrust.rounded(point.latitude),
                                                         longitude: LocationTrust.rounded(point.longitude)))
            }
            if results.isEmpty { problemKey = "Couldn't find that. Check the words or your connection." }
        }
    }

    private func choose(_ result: PlaceMapFound) {
        typing = false
        results = []
        query = result.name
        centre = result.centre
        found = result
        target = PlaceMapTarget(centre: result.centre, radius: radius)
    }
}

struct PlaceMapFound: Identifiable {
    let id = UUID()
    let name: String
    let address: String
    let centre: PlaceCentre

    /// Within a tenth of the size (at least 30 m) it is still that place.
    func isAt(_ point: PlaceCentre, radius: Int) -> Bool {
        ConditionEvaluator.distanceMeters(centre.latitude, centre.longitude, point.latitude, point.longitude)
            <= max(30, Double(radius) / 10)
    }
}

/// Where the map should show: the circle fills a bit over half its width.
struct PlaceMapTarget: Equatable {
    static let smallestCircle: CGFloat = 24
    let id = UUID()
    let centre: PlaceCentre
    let radius: Int
}

/// Apple's map with no location dot, no rotation and no tilt, so the middle of
/// the view is the place and a circle over it is true to size.
private struct PlaceMap: UIViewRepresentable {
    let target: PlaceMapTarget?
    let radius: Int
    let onMove: (_ centre: PlaceCentre, _ circleWidth: CGFloat) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> SizedMapView {
        let map = SizedMapView()
        map.delegate = context.coordinator
        map.showsUserLocation = false
        map.isRotateEnabled = false
        map.isPitchEnabled = false
        map.insetsLayoutMarginsFromSafeArea = false
        map.onResize = { [weak map, weak coordinator = context.coordinator] in
            guard let map, let coordinator else { return }
            coordinator.show(coordinator.parent.target, on: map)
            coordinator.report(map)
        }
        return map
    }

    func updateUIView(_ map: SizedMapView, context: Context) {
        let coordinator = context.coordinator
        coordinator.parent = self
        coordinator.show(target, on: map)
        if coordinator.radius != radius {
            coordinator.radius = radius
            coordinator.report(map)
        }
    }

    final class Coordinator: NSObject, MKMapViewDelegate {
        var parent: PlaceMap
        var radius: Int
        private var shown: UUID?
        /// The exact centre the app asked for, kept until the user moves the
        /// map, so changing the size never nudges the place.
        private var anchor: PlaceCentre?

        init(_ parent: PlaceMap) {
            self.parent = parent
            radius = parent.radius
        }

        func show(_ target: PlaceMapTarget?, on map: MKMapView) {
            // Before the first layout there is no size to fit the circle in.
            guard let target, target.id != shown, map.bounds.width > 0 else { return }
            shown = target.id
            let middle = MKMapPoint(Self.coordinate(target.centre))
            let side = Double(target.radius) * 2 * 1.7
                * MKMapPointsPerMeterAtLatitude(target.centre.latitude)
            map.setVisibleMapRect(MKMapRect(x: middle.x - side / 2, y: middle.y - side / 2,
                                            width: side, height: side), animated: false)
            anchor = target.centre
            report(map)
        }

        func mapViewDidChangeVisibleRegion(_ map: MKMapView) { report(map) }

        /// The point in the middle of the view and the circle's true width.
        func report(_ map: MKMapView) {
            guard map.bounds.width > 0 else { return }
            let middle = CGPoint(x: map.bounds.midX, y: map.bounds.midY)
            let point = map.convert(middle, toCoordinateFrom: map)
            guard CLLocationCoordinate2DIsValid(point) else { return }
            let metersPerPoint = map.visibleMapRect.width * MKMetersPerMapPointAtLatitude(point.latitude)
                / Double(map.bounds.width)
            guard metersPerPoint.isFinite, metersPerPoint > 0 else { return }
            let width = CGFloat(Double(parent.radius) * 2 / metersPerPoint)
            if let kept = anchor {
                let at = map.convert(Self.coordinate(kept), toPointTo: map)
                if hypot(at.x - middle.x, at.y - middle.y) > 1.5 { anchor = nil }
            }
            let centre = anchor ?? PlaceCentre(latitude: LocationTrust.rounded(point.latitude),
                                               longitude: LocationTrust.rounded(point.longitude))
            // Never change SwiftUI state while it is updating this view.
            DispatchQueue.main.async { [parent] in parent.onMove(centre, width) }
        }

        private static func coordinate(_ centre: PlaceCentre) -> CLLocationCoordinate2D {
            CLLocationCoordinate2D(latitude: centre.latitude, longitude: centre.longitude)
        }
    }
}

/// Says when it gets a size: the first layout, turning or unfolding the phone.
private final class SizedMapView: MKMapView {
    var onResize: (() -> Void)?
    private var laidOut = CGSize.zero

    override func layoutSubviews() {
        super.layoutSubviews()
        guard bounds.size != laidOut else { return }
        laidOut = bounds.size
        onResize?()
    }
}
