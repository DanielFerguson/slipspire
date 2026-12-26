import SwiftUI

struct ChapterArt: View {
    let id: String

    // The illustrated atlas has slightly different horizons. Crop at the
    // painted seams before scaling so no neighbouring scene can bleed in.
    private static let strips: [String: UIImage] = {
        guard let image = UIImage(named: "Artwork/chapters-v1.png")?.cgImage else { return [:] }
        let bounds = [0, 235, 473, 709, 944, 1164, 1399, 1659]
        var result: [String: UIImage] = [:]
        for (i, name) in ["powder", "ridges", "currents", "shifting", "fracture", "mechanisms", "summit"].enumerated() {
            let crop = CGRect(x: 0, y: bounds[i] + 2, width: image.width, height: bounds[i + 1] - bounds[i] - 4)
            if let strip = image.cropping(to: crop) { result[name] = UIImage(cgImage: strip) }
        }
        return result
    }()

    var body: some View {
        GeometryReader { proxy in
            let art = Self.strips[id].map { Image(uiImage: $0) } ?? Art.image("foundation-banner-v1")
            art.resizable().scaledToFill()
                .frame(width: proxy.size.width, height: proxy.size.height)
                .clipped()
        }
        .accessibilityHidden(true)
    }
}

struct CourseList: View {
    @Environment(Session.self) private var game
    @Environment(\.accessibilityReduceMotion) private var systemReduced
    @State private var chaptersOpen = false

    let progress: Progress
    let cleared: Int
    private var reduced: Bool { game.reduced || systemReduced }

    private var selection: Binding<Int?> {
        Binding(get: { game.browsing }, set: { value in
            guard let value, game.page == .courses, game.chapters.indices.contains(value) else { return }
            game.browsing = value
        })
    }

    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 12) {
                RoundButton(symbol: "chevron.left", title: "Home") { game.page = .home }
                Button { chaptersOpen = true } label: {
                    HStack(spacing: 5) {
                        Text("Chapters").font(.system(.title2, design: .rounded, weight: .heavy))
                        Image(systemName: "chevron.down").font(.subheadline.bold())
                    }.frame(minHeight: 44)
                }
                .buttonStyle(Press())
                .accessibilityIdentifier("chapters")
                Spacer(minLength: 0)
                StarTotal()
            }
            .padding(.horizontal, 16)
            .lineLimit(1).minimumScaleFactor(0.74)
            .dynamicTypeSize(...DynamicTypeSize.xLarge)

            GeometryReader { proxy in
                let size = proxy.size
                if reduced {
                    page(game.browsing, size: size)
                        .id(game.browsing)
                        .contentShape(Rectangle())
                        .simultaneousGesture(DragGesture(minimumDistance: 30).onEnded { value in
                            let delta = value.translation
                            if abs(delta.width) > max(55, abs(delta.height) * 1.6) {
                                select(game.browsing + (delta.width < 0 ? 1 : -1))
                            }
                        })
                } else {
                    // The scroll view owns the pan, so an interrupted swipe can
                    // reverse in place and a vertical drag can still scroll cards.
                    ScrollView(.horizontal) {
                        LazyHStack(spacing: 0) {
                            ForEach(game.chapters.indices, id: \.self) { i in
                                page(i, size: size)
                                    .accessibilityElement(children: .contain)
                                    .accessibilityHidden(i != game.browsing)
                            }
                        }
                        .scrollTargetLayout()
                        .background {
                            GeometryReader { strip in
                                let x = strip.frame(in: .named("chapters")).minX
                                Color.clear.preference(key: ChapterPosition.self, value: -x / max(1, size.width))
                            }
                        }
                    }
                    .scrollIndicators(.hidden, axes: .horizontal)
                    .scrollTargetBehavior(.paging)
                    .scrollPosition(id: selection, anchor: .center)
                    .coordinateSpace(name: "chapters")
                }
            }
        }
        .padding(.top, 9)
        .padding(.bottom, 12)
        .onChange(of: game.browsing) { _, i in
            guard game.page == .courses, UIAccessibility.isVoiceOverRunning else { return }
            UIAccessibility.post(notification: .pageScrolled, argument: game.chapters[i].title)
        }
        .sheet(isPresented: $chaptersOpen) {
            NavigationStack {
                ScrollView {
                    VStack(spacing: 12) {
                        ForEach(game.chapters.indices, id: \.self) { i in
                            let item = game.chapters[i]
                            Button {
                                game.browsing = i
                                chaptersOpen = false
                            } label: {
                                HStack(spacing: 12) {
                                    ChapterArt(id: item.id).frame(width: 80, height: 58).clipShape(.rect(cornerRadius: 10))
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(item.title).font(.headline)
                                        Text("\(item.range.count) courses" + (item.preview ? " · Preview" : ""))
                                            .font(.subheadline).foregroundStyle(Color.frost)
                                    }
                                    Spacer()
                                    if game.browsing == i { Image(systemName: "checkmark").foregroundStyle(Color.mintIce) }
                                    else if item.range.lowerBound > cleared { Image(systemName: "lock.fill") }
                                }.padding(10).iceGlass()
                            }.buttonStyle(Press())
                            .accessibilityIdentifier("jump-" + item.id)
                        }
                    }.padding(.horizontal)
                }
                .navigationTitle("Chapters")
                .background(Color.polar)
                .toolbar { Button("Done") { chaptersOpen = false } }
            }
            .tint(Color.mintIce)
        }
    }

    private func select(_ next: Int) {
        guard game.chapters.indices.contains(next) else { return }
        withAnimation(reduced ? nil : .snappy(duration: 0.32)) { game.browsing = next }
    }

    private func page(_ i: Int, size: CGSize) -> some View {
        ChapterPage(index: i, progress: progress, cleared: cleared, select: select)
            .padding(.horizontal, 16)
            .frame(width: size.width, height: size.height)
    }
}

// The chapter is fixed for the life of this page, including while it slides offscreen.
private struct ChapterPage: View {
    @Environment(Session.self) private var game
    @Environment(\.dynamicTypeSize) private var type
    let index: Int
    let progress: Progress
    let cleared: Int
    let select: (Int) -> Void
    private var chapter: Chapter { game.chapters[index] }

    var body: some View {
        GeometryReader { proxy in
            let gap: CGFloat = proxy.size.height < 650 ? 7 : 11
            let height = min(133, max(77, proxy.size.height * (chapter.range.count == 12 ? 0.15 : 0.21)))
            let rows = (chapter.range.count + 1) / 2
            let rowHeight = (proxy.size.height - height) / CGFloat(rows) - gap
            VStack(spacing: gap) {
                banner.frame(height: height)
                if type.isAccessibilitySize || rowHeight < 71 {
                    ScrollView {
                        LazyVStack(spacing: gap) {
                            ForEach(chapter.range, id: \.self) { i in
                                card(i, compact: false, large: true)
                            }
                        }
                    }
                } else {
                    VStack(spacing: gap) {
                        ForEach(0..<rows, id: \.self) { row in
                            let i = chapter.range.lowerBound + row * 2
                            HStack(spacing: gap) {
                                card(i, compact: rowHeight < 90, large: false)
                                if i + 1 < chapter.range.upperBound {
                                    card(i + 1, compact: rowHeight < 90, large: false)
                                }
                            }
                            .frame(height: min(116, rowHeight))
                        }
                    }
                    .dynamicTypeSize(...DynamicTypeSize.xLarge)
                    if chapter.range.count < 10 && proxy.size.height > 540 {
                        Spacer(minLength: 1)
                        footnote
                        Spacer(minLength: 1)
                    }
                }
            }
        }
    }

    private var banner: some View {
        ChapterArt(id: chapter.id)
            .overlay {
                LinearGradient(colors: [.polar.opacity(0.15), .polar.opacity(0.12), .polar.opacity(0.95)],
                               startPoint: .top, endPoint: .bottom)
            }
            .overlay {
                HStack(spacing: 5) {
                    chapterButton(-1)
                    VStack(spacing: 3) {
                        Spacer(minLength: 0)
                        Text("\(index + 1) / \(game.chapters.count)" + (chapter.preview ? "   ·   PREVIEW" : ""))
                            .font(.system(size: 12, weight: .heavy, design: .rounded)).tracking(1.5)
                        Text(chapter.title).font(.system(size: 23, weight: .heavy, design: .rounded))
                            .lineLimit(1).minimumScaleFactor(0.68)
                    }
                    .shadow(color: .polar, radius: 3)
                    .shadow(color: .polar, radius: 1)
                    .frame(maxWidth: .infinity)
                    .padding(.bottom, 8)
                    .accessibilityElement(children: .combine)
                    chapterButton(1)
                }.padding(.horizontal, 6)
            }
            .clipShape(.rect(cornerRadius: 17))
            .overlay(RoundedRectangle(cornerRadius: 17).strokeBorder(Color.frost.opacity(0.25)))
    }

    private func chapterButton(_ delta: Int) -> some View {
        let previous = delta == -1
        return Button { select(index + delta) } label: {
            Image(systemName: previous ? "chevron.left" : "chevron.right")
                .font(.system(size: 17, weight: .black)).frame(width: 44, height: 44)
                .background(.black.opacity(0.45), in: Circle())
        }
        .buttonStyle(Press())
        .accessibilityLabel(previous ? "Previous chapter" : "Next chapter")
        .accessibilityIdentifier((previous ? "previous-" : "next-") + chapter.id)
        .disabled(!game.chapters.indices.contains(index + delta))
    }

    private var footnote: some View {
        let locked = chapter.range.lowerBound > cleared
        let earned = chapter.range.filter { progress.records[game.courses[$0].id] != nil }.count
        return HStack(spacing: 10) {
            Image(systemName: locked ? "lock.fill" : "flag.checkered")
            Text(locked ? "Clear \(game.chapters[index - 1].title) to unlock." :
                    "\(earned) of \(chapter.range.count) courses cleared")
        }
        .font(.system(.subheadline, design: .rounded, weight: .bold))
        .foregroundStyle(Color.frost)
        .multilineTextAlignment(.center)
    }

    private func card(_ i: Int, compact: Bool, large: Bool) -> some View {
        let course = game.courses[i]
        let record = progress.records[course.id]
        let locked = i > cleared
        let saved = progress.bookmarks[course.id]
        let current = !locked && (saved != nil || i == cleared)
        let number = i - chapter.range.lowerBound + 1
        let detail = saved.map { "Resume · \($0.moves.count) " + ($0.moves.count == 1 ? "move" : "moves") }
            ?? ("Target \(course.par)" + (record.map { "  ·  Best \($0.best)" } ?? ""))
        return Button { game.play(i) } label: {
            VStack(alignment: .leading, spacing: compact ? 2 : 5) {
                HStack(spacing: 5) {
                    Text(String(format: "%02d", number))
                        .font(.system(.footnote, design: .rounded, weight: .black))
                        .foregroundStyle(current ? Color.mintIce : .frost)
                    if record?.unassisted == true {
                        SoloMark(size: 14).foregroundStyle(Color.mintIce)
                    }
                    if course.whiteout {
                        Image(systemName: "snowflake")
                            .foregroundStyle(record?.whiteout == true ? Color.sun : .frost)
                    }
                    Spacer(minLength: 0)
                    if let record {
                        HStack(spacing: 2) {
                            ForEach(0..<3, id: \.self) { index in
                                let earned = [true, record.best == course.par, record.clean][index]
                                Image(systemName: earned ? "star.fill" : "star")
                                    .foregroundStyle(earned ? Color.sun : .frost.opacity(0.6))
                            }
                        }
                    } else {
                        Image(systemName: locked ? "lock.fill" : "play.fill").foregroundStyle(locked ? Color.frost : .mintIce)
                    }
                }
                .font(.system(size: 13, weight: .bold))
                Text(course.name)
                    .font(.system(compact ? .callout : .headline, design: .rounded, weight: .bold))
                    .lineLimit(large ? nil : 1).minimumScaleFactor(0.7)
                Text(detail).foregroundStyle(saved == nil ? Color.frost : Color.mintIce)
                    .font(.system(compact ? .caption : .footnote, design: .rounded, weight: .semibold))
                    .lineLimit(large ? nil : 1).minimumScaleFactor(0.78)
            }
            .padding(.horizontal, compact ? 10 : 13)
            .padding(.vertical, large ? 12 : 0)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .iceGlass(15)
            .overlay(RoundedRectangle(cornerRadius: 15).strokeBorder(current ? Color.mintIce : .clear, lineWidth: 2))
        }
        .buttonStyle(Press())
        .disabled(locked)
        .accessibilityIdentifier("course-" + course.id)
        .accessibilityLabel("Course \(number), \(course.name). " +
            (locked ? "Locked" : "\(detail). \(record?.medals(course) ?? 0) stars." +
                (record?.unassisted == true ? " Solo." : "") + (record?.whiteout == true ? " Whiteout." : "")))
    }
}
