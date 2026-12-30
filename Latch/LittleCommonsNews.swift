//
//  LittleCommonsNews.swift
//  Little commons in demora: the once-only news sheet, the credit in Today's
//  top corner, and "also by little commons" at the bottom of You (built in:
//  nothing is loaded, plain links to each app's web page).
//
//  "demora is now part of little commons" (2.2.0): one sheet, once, for
//  people who already had demora set up. New installs never see it
//  (`AppModel.completeInitialSetup` marks it seen). It goes before the LEVEL
//  gift card, and the two never share an open. Nothing is sent; the link only
//  opens littlecommons.org in the browser.
//

import SwiftUI

enum LittleCommonsNews {
    static let seenKey = "latch.littleCommons.seen"
    static let url = URL(string: "https://littlecommons.org/")!

    /// Set in memory when this open already showed something of its own (this
    /// sheet, or the 2.0 welcome): anything else waits for the next open.
    @MainActor static var openIsTaken = false

    @MainActor static func isDue(seen: Bool) -> Bool { !seen && !openIsTaken }
    /// The LEVEL card's turn comes only once this has been seen, in a later open.
    @MainActor static func allowsLevelCard(seen: Bool) -> Bool { seen && !openIsTaken }
}

struct LittleCommonsFirstOpen: ViewModifier {
    /// False while the opening plays.
    let ready: Bool
    @AppStorage(LittleCommonsNews.seenKey, store: SharedStore.defaults)
    private var seen = false
    @State private var showing = false

    func body(content: Content) -> some View {
        content
            .task(id: ready) {
                #if DEBUG
                if DemoMode.isOn { return }
                #endif
                guard ready, LittleCommonsNews.isDue(seen: seen) else { return }
                try? await Task.sleep(nanoseconds: 500_000_000)
                guard !Task.isCancelled, LittleCommonsNews.isDue(seen: seen) else { return }
                LittleCommonsNews.openIsTaken = true
                showing = true
            }
            .sheet(isPresented: $showing) {
                // Seen once it is really on screen, however it is closed.
                LittleCommonsSheet().onAppear { seen = true }
            }
    }
}

struct LittleCommonsSheet: View {
    @AppAccent private var accent
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DemoraSpace.l) {
                Text(tr("demora is now part of little commons"))
                    .demoraType(.pageTitle)
                    .foregroundStyle(Ink.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                Text(tr("little commons is a home for small, free apps with open code. No ads, no accounts, no tracking."))
                    .demoraType(.body)
                    .foregroundStyle(Ink.ink)
                    .fixedSize(horizontal: false, vertical: true)
                Text(tr("Nothing changes in your app. Your rules, waits and contacts stay as they are."))
                    .demoraType(.body)
                    .foregroundStyle(Ink.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, DemoraSpace.pageGutter)
            .padding(.top, DemoraSpace.xl)
            .padding(.bottom, DemoraSpace.l)
            .frame(maxWidth: DemoraSpace.maxContentWidth, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: DemoraSpace.xs) {
                Button(tr("Continue")) { dismiss() }
                    .buttonStyle(DemoraPrimaryButtonStyle())
                Button(tr("See little commons")) { openURL(LittleCommonsNews.url) }
                    .buttonStyle(.plain)
                    .font(DemoraType.button)
                    .foregroundStyle(accent)
                    .frame(minHeight: 44)
            }
            .padding(.horizontal, DemoraSpace.pageGutter)
            .padding(.vertical, DemoraSpace.s)
            .frame(maxWidth: DemoraSpace.maxContentWidth)
            .frame(maxWidth: .infinity)
            .background(Ink.paper)
        }
        .background(Ink.paper.ignoresSafeArea())
        .presentationDetents([.medium, .large])
    }
}

/// The bird alone, in the color around it. Grows with footnote text, up to
/// any limit set around it.
private struct LittleCommonsBirdIcon: View {
    let size: CGFloat
    @ScaledMetric(relativeTo: .footnote) private var scale = 1.0

    var body: some View {
        let height = size * scale
        LittleCommonsBird()
            .stroke(style: StrokeStyle(lineWidth: height * LittleCommonsBird.line,
                                       lineCap: .round, lineJoin: .round))
            .frame(width: height * LittleCommonsBird.aspect, height: height)
            .environment(\.layoutDirection, .leftToRight)   // a logo never flips
    }
}

// MARK: - By little commons (top corner of Today)

/// A quiet credit, not a button: the link is at the bottom of You. Where the
/// name doesn't fit on one line, the bird stands alone.
struct LittleCommonsCredit: View {
    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 7) {
                LittleCommonsBirdIcon(size: 13)
                Text(tr("by little commons")).font(.footnote).lineLimit(1).fixedSize()
            }
            LittleCommonsBirdIcon(size: 18)
        }
        .foregroundStyle(Ink.inkSoft)
        // Never louder than demora's own name beside it, which doesn't grow.
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(tr("by little commons"))
    }
}

// MARK: - Also by little commons (bottom of You)

/// The other apps. To add one, add a line here, its logo to the assets and
/// its description to the translations.
struct LittleCommonsApp: Identifiable {
    let name: String
    /// The English text is the translation key.
    let descriptionKey: String
    let page: String
    let logo: String
    /// Square artwork is rounded here; an icon exported with its own shape isn't.
    var isSquare = true
    var id: String { page }
    var url: URL { LittleCommonsNews.url.appendingPathComponent(page, isDirectory: true) }

    static let others = [
        LittleCommonsApp(name: "roce", descriptionKey: "a racing game where the walls make you faster", page: "roce",
                         logo: "CommonsRoce"),
        LittleCommonsApp(name: "ladera", descriptionKey: "a coffee guide to follow while you pour", page: "ladera",
                         logo: "CommonsLadera"),
        LittleCommonsApp(name: "dian", descriptionKey: "a paper-like journal for your days", page: "dian",
                         logo: "CommonsDian", isSquare: false),
        LittleCommonsApp(name: "abcdash", descriptionKey: "how fast can you type the alphabet?", page: "abcdash",
                         logo: "CommonsAbcdash"),
        LittleCommonsApp(name: "dot remote", descriptionKey: "your coffee scale on one calm screen", page: "dot-remote",
                         logo: "CommonsDotRemote"),
        LittleCommonsApp(name: "so la", descriptionKey: "learn to read sheet music", page: "so-la",
                         logo: "CommonsSoLa"),
        LittleCommonsApp(name: "pinza", descriptionKey: "keeps track of your clothes and what needs a wash", page: "pinza",
                         logo: "CommonsPinza"),
    ]
}

/// The same in every little commons app: the bird and heading, the other apps,
/// then the website.
struct LittleCommonsSection: View {
    @AppAccent private var accent

    var body: some View {
        VStack(alignment: .leading, spacing: DemoraSpace.cardGap) {
            HStack(spacing: DemoraSpace.xs) {
                LittleCommonsBirdIcon(size: 16)
                    .foregroundStyle(Ink.inkSoft)
                    .accessibilityHidden(true)
                SectionHeader(tr("also by little commons"))
            }
            VStack(spacing: 0) {
                ForEach(LittleCommonsApp.others) { app in
                    if app.id != LittleCommonsApp.others.first?.id { YouRowDivider() }
                    row(app)
                }
            }
            .paperCard(padding: 0)
            Link(destination: LittleCommonsNews.url) {
                HStack(spacing: DemoraSpace.xs) {
                    Text(tr("little commons website"))
                        .multilineTextAlignment(.leading)
                    Image(systemName: "arrow.up.right").imageScale(.small).accessibilityHidden(true)
                }
                .demoraType(.body)
                .foregroundStyle(accent)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }

    private func row(_ app: LittleCommonsApp) -> some View {
        Link(destination: app.url) {
            HStack(spacing: DemoraSpace.s) {
                Image(app.logo)
                    .resizable()
                    .interpolation(.high)
                    .frame(width: 48, height: 48)
                    .clipShape(RoundedRectangle(cornerRadius: app.isSquare ? 11 : 0, style: .continuous))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: DemoraSpace.xxs) {
                    Text(verbatim: app.name).demoraType(.body).foregroundStyle(Ink.ink)
                    Text(tr(app.descriptionKey))
                        .demoraType(.meta)
                        .foregroundStyle(Ink.inkSoft)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, DemoraSpace.cardPadding)
            .padding(.vertical, DemoraSpace.s)
            .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(app.name + ", " + tr(app.descriptionKey))
    }
}

/// Contact, source code and privacy as icons; VoiceOver and a long press at
/// large text sizes say what each is.
struct LittleCommonsLinks: View {
    var body: some View {
        HStack(spacing: DemoraSpace.l) {
            icon(tr("Contact us"), "envelope", URL(string: "mailto:hello@littlecommons.org?subject=demora")!)
            icon(tr("Source code"), "chevron.left.forwardslash.chevron.right",
                 URL(string: "https://github.com/littlecommons/demora-app")!)
            icon(tr("Privacy"), "hand.raised", AppVersion.privacyURL)
        }
        .frame(maxWidth: .infinity)
    }

    private func icon(_ name: String, _ symbol: String, _ url: URL) -> some View {
        Link(destination: url) {
            Image(systemName: symbol)
                .font(.system(size: 20, weight: .medium))   // fixed, like its circle
                .foregroundStyle(Ink.ink)
                .frame(width: 56, height: 56)
                .background(Ink.card, in: Circle())
                .overlay(Circle().strokeBorder(Ink.hairline, lineWidth: 1))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(name)
        .accessibilityShowsLargeContentViewer { Label(name, systemImage: symbol) }
    }
}
