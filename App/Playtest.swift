#if DEBUG
import SwiftUI

/// Present the lab over Settings so the original hierarchy, attempt and
/// navigation stay exactly where they were. Discard the lab on dismissal.
struct PlaytestEntry: View {
    @Environment(Session.self) private var campaign
    @State private var visit: Visit?

    private struct Visit: Identifiable {
        let id = UUID()
        let session: Session
    }

    var body: some View {
        Button {
            visit = Visit(session: campaign.makePlaytest())
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "flask.fill")
                    .font(.title3)
                    .foregroundStyle(Color.mintIce)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Playtest").font(.headline).foregroundStyle(.white)
                    Text("Developer tools · Separate from your saves")
                        .font(.footnote).foregroundStyle(Color.frost)
                }
                Spacer()
                Image(systemName: "chevron.right").font(.footnote.bold()).foregroundStyle(Color.frost)
            }
            .padding(.vertical, 3)
        }
        .accessibilityIdentifier("open-playtest")
        .fullScreenCover(item: $visit) { visit in
            PlaytestRoot()
                .environment(visit.session)
                .preferredColorScheme(.dark)
                .task(id: visit.session.progress.options.sound) { await visit.session.prepareFeedback() }
        }
    }
}

struct PlaytestRoot: View {
    @Environment(Session.self) private var game
    @Environment(\.dismiss) private var dismiss
    @State private var tab: Tab = .levels
    @State private var query = ""
    @State private var chapterID: String?
    @State private var scrollID: String?
    @State private var sceneScrollID: String?

    private enum Tab: String, CaseIterable {
        case levels = "Levels", scenes = "Scenes", feedback = "Feedback"
    }

    var body: some View {
        @Bindable var game = game
        ZStack {
            Color.polar.ignoresSafeArea()
            if game.page == .game {
                Aurora(home: false, region: game.course.chapterID)
                GameView()
            } else {
                menu
            }
        }
        .fontDesign(.rounded)
        .foregroundStyle(.white)
        .tint(Color.mintIce)
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
        .accessibilityIdentifier("playtest")
        .accessibilityHidden(game.sheet != nil)
        .sheet(item: $game.sheet) { item in
            Preferences(page: item)
                .presentationBackground(Color.polar)
                .presentationDragIndicator(.visible)
                .presentationDetents([.large])
        }
    }

    private var menu: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Label("Playtest", systemImage: "flask.fill")
                        .font(.system(.title, design: .rounded, weight: .heavy))
                        .foregroundStyle(.white, Color.mintIce)
                        .accessibilityAddTraits(.isHeader)
                    Spacer()
                    Button { game.sheet = .settings } label: {
                        Image(systemName: "gearshape.fill").font(.title3).frame(width: 44, height: 44)
                    }
                    .accessibilityLabel("Playtest settings")
                    .accessibilityIdentifier("test-options")
                    Button("Done") { dismiss() }
                        .font(.headline).frame(minHeight: 44)
                        .accessibilityIdentifier("exit-playtest")
                }
                Text("Your campaign stays untouched. Tests and settings reset when you exit.")
                    .font(.subheadline).foregroundStyle(Color.frost)
                    .fixedSize(horizontal: false, vertical: true)
                Picker("Playtest tools", selection: $tab) {
                    ForEach(Tab.allCases, id: \.self) { tab in Text(tab.rawValue).tag(tab) }
                }
                .pickerStyle(.segmented)
                .padding(.top, 4)
                .accessibilityIdentifier("test-tabs")
            }
            .padding(.horizontal, 18)
            .padding(.top, 5)
            .padding(.bottom, 12)
            .dynamicTypeSize(...DynamicTypeSize.xxLarge)
            switch tab {
            case .levels: levels
            case .scenes: scenes
            case .feedback:
                NavigationStack { FeedbackPreview().toolbar(.hidden, for: .navigationBar) }
            }
        }
    }

    private var levels: some View {
        VStack(spacing: 8) {
            HStack(spacing: 9) {
                HStack {
                    Image(systemName: "magnifyingglass").foregroundStyle(Color.frost)
                    TextField("Name or number", text: $query)
                        .autocorrectionDisabled()
                        .submitLabel(.search)
                        .accessibilityIdentifier("test-search")
                    if !query.isEmpty {
                        Button { query = "" } label: {
                            Image(systemName: "xmark.circle.fill").frame(width: 32, height: 44)
                        }
                        .accessibilityLabel("Clear search")
                    }
                }
                .padding(.horizontal, 12)
                .frame(minHeight: 46)
                .iceGlass(14)
                Menu {
                    Button("All chapters") { chapterID = nil }
                    ForEach(game.chapters) { chapter in
                        Button(chapter.title) { chapterID = chapter.id }
                    }
                } label: {
                    HStack(spacing: 6) {
                        Text(game.chapters.first { $0.id == chapterID }?.title ?? "All chapters")
                            .lineLimit(1).minimumScaleFactor(0.72)
                        Image(systemName: "chevron.down").font(.caption.bold())
                    }
                    .font(.subheadline.bold())
                    .padding(.horizontal, 11).frame(minHeight: 46).iceGlass(14)
                }
                .accessibilityIdentifier("test-chapter")
            }
            .padding(.horizontal, 16)
            .dynamicTypeSize(...DynamicTypeSize.xxLarge)
            let groups = filteredChapters
            if groups.isEmpty {
                ContentUnavailableView {
                    Label("No matching levels", systemImage: "magnifyingglass")
                } actions: {
                    Button("Show all levels") { query = ""; chapterID = nil }
                }
            } else {
                ScrollView {
                    LazyVStack(spacing: 8) {
                        ForEach(groups, id: \.chapter.id) { group in
                            chapterHeading(group.chapter)
                            ForEach(group.levels, id: \.self) { i in
                                levelRow(i).id(game.courses[i].id)
                            }
                        }
                    }
                    .scrollTargetLayout()
                    .padding(.horizontal, 16).padding(.bottom, 12)
                }
                .scrollDismissesKeyboard(.interactively)
                .scrollPosition(id: $scrollID, anchor: .top)
            }
        }
        .onChange(of: query) { scrollID = nil }
        .onChange(of: chapterID) { scrollID = nil }
    }

    private var filteredChapters: [(chapter: Chapter, levels: [Int])] {
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let n = Int(text.trimmingCharacters(in: CharacterSet(charactersIn: "#")))
        return game.chapters.compactMap { chapter in
            guard chapterID == nil || chapterID == chapter.id else { return nil }
            let matching = chapter.range.filter { index in
                text.isEmpty || index + 1 == n || chapter.title.localizedCaseInsensitiveContains(text)
                    || game.courses[index].name.localizedCaseInsensitiveContains(text)
            }
            return matching.isEmpty ? nil : (chapter, matching)
        }
    }

    private func chapterHeading(_ chapter: Chapter) -> some View {
        ChapterArt(id: chapter.id)
            .frame(height: 74)
            .overlay(LinearGradient(colors: [.polar.opacity(0.84), .clear], startPoint: .leading, endPoint: .trailing))
            .overlay(alignment: .leading) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(chapter.title).font(.title3.weight(.heavy))
                    Text("Levels \(chapter.range.lowerBound + 1)–\(chapter.range.upperBound)").iceLabel()
                }
                .shadow(color: .black, radius: 2)
                .padding(.leading, 14)
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isHeader)
            }
            .clipShape(.rect(cornerRadius: 16))
            .padding(.top, 6)
            .dynamicTypeSize(...DynamicTypeSize.xLarge)
    }

    private func levelRow(_ i: Int) -> some View {
        let course = game.courses[i]
        return HStack(spacing: 0) {
            Button {
                game.play(i, resume: false)
            } label: {
                HStack(spacing: 13) {
                    Text(String(format: "%02d", i + 1))
                        .font(.headline.monospacedDigit().weight(.heavy))
                        .foregroundStyle(Color.mintIce)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(course.name).font(.headline)
                        Text("Target \(course.par) · \(course.width - 2) × \(course.height - 2)")
                            .font(.footnote.monospacedDigit()).foregroundStyle(Color.frost)
                    }
                    Spacer()
                    Image(systemName: "play.fill").font(.subheadline).foregroundStyle(Color.mintIce)
                }
                .padding(.horizontal, 15).padding(.vertical, 12)
            }
            .accessibilityLabel("Play level \(i + 1), \(course.name). Target \(course.par).")
            .accessibilityIdentifier("test-level-\(i + 1)")
            if course.whiteout {
                Divider().frame(height: 30)
                Button {
                    game.play(i, resume: false, whiteout: true)
                } label: {
                    Image(systemName: "snowflake").font(.title3.bold())
                        .frame(width: 53, height: 52).foregroundStyle(Color.frost)
                }
                .accessibilityLabel("Play \(course.name) in Whiteout")
                .accessibilityIdentifier("test-snow-\(i + 1)")
            }
        }
        .buttonStyle(Press())
        .iceGlass(16)
    }

    private var scenes: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 8) {
                Text("Start one move before an interaction. Swipe yourself or tap the play button to run it again.")
                    .font(.subheadline).foregroundStyle(Color.frost)
                    .padding(.vertical, 3)
                ForEach(PracticeScene.allCases) { scene in
                    if let heading = scene.groupHeading {
                        Text(heading).iceLabel().padding(.top, 8)
                    }
                    Button { game.stage(scene) } label: {
                        HStack(spacing: 13) {
                            Image(systemName: scene.symbol)
                                .font(.title2.bold()).foregroundStyle(scene.accent)
                                .frame(width: 42, height: 42)
                                .background(scene.accent.opacity(0.11), in: .circle)
                            VStack(alignment: .leading, spacing: 4) {
                                Text(scene.title).font(.headline)
                                Text(game.courses.first { $0.id == scene.courseID }?.name ?? "")
                                    .font(.subheadline).foregroundStyle(Color.frost)
                            }
                            Spacer()
                            Image(systemName: scene.direction.map { "arrow." + $0.rawValue } ?? "arrow.uturn.backward")
                                .font(.headline).foregroundStyle(scene.accent)
                        }
                        .padding(13)
                        .iceGlass(16)
                    }
                    .buttonStyle(Press())
                    .id(scene.id)
                    .accessibilityIdentifier("scene-" + scene.id)
                    .accessibilityHint(scene.instruction)
                }
            }
            .scrollTargetLayout()
            .padding(.horizontal, 16).padding(.bottom, 12)
        }
        .scrollPosition(id: $sceneScrollID, anchor: .top)
    }
}

private extension PracticeScene {
    var groupHeading: String? {
        switch self {
        case .wall: "Ice and obstacles"
        case .pressure: "Switches and runes"
        case .undo: "Movement and visibility"
        case .perfect: "Celebrations"
        default: nil
        }
    }

    var accent: Color {
        switch self {
        case .perfect, .chapter, .summit, .seal, .rune: .sun
        case .crack, .fall: .orange
        case .pressure, .toggle, .push: .cyan
        default: .mintIce
        }
    }
}
#endif
