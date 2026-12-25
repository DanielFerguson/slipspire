import SwiftUI

struct Home: View {
    @Environment(Session.self) private var game
    @Environment(\.accessibilityReduceMotion) private var systemReduced
    @State private var floating = false

    private var canResume: Bool { game.progress.resume(in: game.courses) != nil }
    private var playName: String {
        if canResume { return "Resume" }
        if game.allClear { return "Choose a course" }
        return game.cleared == 0 ? "Start sliding" : "Continue"
    }

    var body: some View {
        GeometryReader { proxy in
            let compact = proxy.size.height < 670
            let reduce = game.progress.options.reducedMotion || systemReduced
            VStack(spacing: 0) {
                HStack {
                    StarTotal()
                    Spacer()
                    RoundButton(symbol: "gearshape.fill", title: "Settings") { game.sheet = .settings }
                }
                .padding(.top, 9)
                Spacer(minLength: 6)

                VStack(spacing: compact ? 8 : 15) {
                    mascot(side: min(proxy.size.width * 0.60, proxy.size.height * 0.295),
                           floating: floating && !reduce)
                    Text("SLIPSPIRE")
                        .font(.system(size: 73, weight: .black, design: .rounded))
                        .tracking(-2.6)
                        .lineLimit(1)
                        .minimumScaleFactor(0.45)
                        .foregroundStyle(.linearGradient(colors: [.white, .white, Color(red: 0.55, green: 0.89, blue: 1)],
                                                         startPoint: .top, endPoint: .bottom))
                        .shadow(color: Color(red: 0, green: 0.38, blue: 0.68), radius: 0, y: 4)
                        .shadow(color: .cyan.opacity(0.36), radius: 20)
                        .accessibilityLabel("Slipspire")
                    Text("Plan the angle. Commit to the glide.")
                        .font(.system(size: 17, weight: .semibold, design: .rounded))
                        .foregroundStyle(Color.frost).lineLimit(1).minimumScaleFactor(0.8)
                }
                Spacer(minLength: 18)

                VStack(spacing: compact ? 20 : 30) {
                    VStack(spacing: 12) {
                        HStack {
                            Text("Foundation").iceLabel()
                            Spacer()
                            Text("\(game.cleared) / \(game.courses.count) cleared")
                                .font(.system(size: 15, weight: .bold, design: .rounded))
                                .foregroundStyle(Color.mintIce)
                        }
                        HStack(spacing: 4) {
                            ForEach(game.courses.indices, id: \.self) { index in
                                Capsule().fill(index < game.cleared ? Color.mintIce : Color.frost.opacity(0.20))
                                    .frame(height: 7)
                            }
                        }
                        .accessibilityHidden(true)
                    }
                    .padding(.horizontal, 4)

                    PrimaryButton(label: playName, systemImage: "play.fill") {
                        if game.allClear && !canResume { game.page = .courses }
                        else { game.play(game.nextIndex, resume: true) }
                    }
                    .accessibilityIdentifier("start")

                    HStack(spacing: 0) {
                        Button { game.page = .courses } label: {
                            Label("Courses", systemImage: "square.grid.2x2.fill")
                                .frame(maxWidth: .infinity, minHeight: 48)
                        }
                        Rectangle().fill(.white.opacity(0.22)).frame(width: 1, height: 21)
                        Button { game.sheet = .instructions } label: {
                            Label("How to play", systemImage: "questionmark.circle.fill")
                                .frame(maxWidth: .infinity, minHeight: 48)
                        }
                    }
                    .buttonStyle(Press())
                    .font(.system(size: 16, weight: .bold, design: .rounded))
                    .lineLimit(1).minimumScaleFactor(0.8)
                }
                .padding(.horizontal, 6)
                .padding(.bottom, compact ? 8 : 26)
            }
            .padding(.horizontal, 22)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .onAppear { floating = true }
    }

    private func mascot(side: CGFloat, floating: Bool) -> some View {
        ZStack {
            Circle().fill(.radialGradient(colors: [.cyan.opacity(0.4), .clear], center: .center,
                                          startRadius: 0, endRadius: side * 0.49))
                .scaleEffect(1.4)
            Ellipse()
                .fill(.cyan.opacity(0.2))
                .overlay(Ellipse().stroke(Color.mintIce.opacity(0.52), lineWidth: 1.5))
                .frame(width: side * 0.67, height: side * 0.083)
                .offset(y: side * 0.445)
                .blur(radius: 2)
            Art("home-mascot-v1")
                .rotationEffect(.degrees(floating ? 5 : -4))
                .shadow(color: .cyan.opacity(0.30), radius: 18)
                .offset(y: floating ? -7 : 2)
                .animation(game.reduced ? nil : .easeInOut(duration: 2.3).repeatForever(autoreverses: true), value: floating)
            Image(systemName: "sparkle").font(.system(size: 23)).offset(x: -side * 0.49, y: -side * 0.11)
            Image(systemName: "sparkles").font(.system(size: 29)).foregroundStyle(Color.mintIce)
                .offset(x: side * 0.44, y: -side * 0.30)
        }
        .frame(width: side, height: side)
        .accessibilityHidden(true)
    }
}


struct CourseList: View {
    @Environment(Session.self) private var game

    var body: some View {
        GeometryReader { proxy in
            let compact = proxy.size.height < 690
            let gap: CGFloat = compact ? 7 : 11
            let bannerHeight = min(proxy.size.width / 3, proxy.size.height * (compact ? 0.13 : 0.15))
            VStack(spacing: gap) {
                HStack {
                    RoundButton(symbol: "chevron.left", title: "Home") { game.page = .home }
                    Text("Courses").font(.system(size: 26, weight: .heavy, design: .rounded))
                        .lineLimit(1).minimumScaleFactor(0.74)
                    Spacer()
                    StarTotal()
                }
                Art.image("foundation-banner-v1")
                    .resizable().scaledToFill()
                    .frame(width: proxy.size.width, height: bannerHeight)
                    .overlay {
                        LinearGradient(colors: [.clear, .polar.opacity(0.96)], startPoint: .center, endPoint: .bottom)
                    }
                    .overlay(alignment: .bottomTrailing) {
                        HStack(spacing: 10) {
                            Text("Foundation").font(.system(size: 19, weight: .heavy, design: .rounded))
                            Text("\(game.cleared) / \(game.courses.count)")
                                .font(.system(size: 16, weight: .bold, design: .rounded))
                                .foregroundStyle(Color.mintIce)
                        }
                        .padding(.horizontal, 15)
                        .padding(.bottom, 9)
                    }
                    .clipShape(.rect(cornerRadius: 17))
                ForEach(0..<(game.courses.count / 2), id: \.self) { row in
                    HStack(spacing: gap) {
                        card(row * 2, compact: compact)
                        card(row * 2 + 1, compact: compact)
                    }
                    .frame(maxHeight: .infinity)
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 9)
        .padding(.bottom, 12)
    }

    private func card(_ i: Int, compact: Bool) -> some View {
        let course = game.courses[i]
        let record = game.progress.records[course.id]
        let locked = i > game.cleared
        let current = i == game.nextIndex && !game.allClear
        return Button { game.play(i) } label: {
            VStack(alignment: .leading, spacing: compact ? 2 : 5) {
                HStack {
                    Text(String(format: "%02d", i + 1))
                        .font(.system(size: 14, weight: .black, design: .rounded))
                        .foregroundStyle(current ? Color.mintIce : .frost)
                    Spacer()
                    if let record {
                        HStack(spacing: 3) {
                            ForEach(0..<3, id: \.self) { index in
                                let earned = [true, record.best <= course.par, record.clean][index]
                                Image(systemName: earned ? "star.fill" : "star")
                                    .foregroundStyle(earned ? Color.sun : .frost.opacity(0.6))
                            }
                        }.font(.system(size: 13))
                    } else {
                        Image(systemName: locked ? "lock.fill" : "play.fill")
                            .font(.system(size: 13)).foregroundStyle(locked ? Color.frost : .mintIce)
                    }
                }
                Text(course.name).font(.system(size: compact ? 16 : 18, weight: .bold, design: .rounded))
                    .lineLimit(1).minimumScaleFactor(0.65)
                Text("Target \(course.par)" + (record.map { "  ·  Best \($0.best)" } ?? ""))
                    .foregroundStyle(Color.frost).font(.system(size: compact ? 12 : 13, weight: .semibold))
                    .lineLimit(1).minimumScaleFactor(0.78)
            }
            .padding(.horizontal, compact ? 10 : 14)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .iceGlass(15)
            .overlay(RoundedRectangle(cornerRadius: 15).strokeBorder(current ? Color.mintIce : .clear, lineWidth: 2))
        }
        .buttonStyle(Press())
        .disabled(locked)
        .accessibilityLabel("Course \(i + 1), \(course.name). " + (locked ? "Locked" : "Target \(course.par). \(record?.medals(course) ?? 0) stars"))
    }
}
