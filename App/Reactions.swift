import SwiftUI

extension RinkScene {
    func phase(_ t: CGFloat) -> CGFloat { max(0, min(t, 1)) }

    // One fast compression and a smaller recoil. The final pose is neutral.
    func rebound(_ t: CGFloat) -> CGFloat {
        t < 0.52 ? sin(.pi * t / 0.52) : -0.28 * sin(.pi * (t - 0.52) / 0.48)
    }

    func reactions(_ c: GraphicsContext, flight: Flight, elapsed: TimeInterval) {
        for crossing in flight.crossings {
            let cell = crossing.cell
            let dt = elapsed - crossing.time
            guard dt >= -0.055, dt < 0.24 else { continue }
            var local = c
            let p = grid.center(cell)
            local.translateBy(x: p.x, y: p.y)
            local.scaleBy(x: tile, y: tile)
            if let wind = course.currents[cell] {
                local.rotate(by: wind.angle)
                gust(local, t: phase((dt + 0.055) / 0.225))
            } else if course.fragile.contains(cell) {
                let broken = flight.origin.cracked.contains(cell)
                if !broken && dt > 0 && elapsed < flight.timing.playerImpactTime {
                    var transfer = local
                    transfer.opacity = phase(dt / 0.085)
                    transfer.sprite("fragile-cracked-v1", at: .zero, size: 1.08)
                }
                fissures(local, t: phase(dt / (broken ? 0.22 : 0.14)))
            } else if dt > 0 {
                let t = phase(dt / 0.18)
                let tint: Color = course.runes[cell] != nil ? .sun : .mintIce
                local.stroke(Path(ellipseIn: CGPoint.zero.box(0.53 + t * 0.88)),
                             with: .color(tint.opacity(1 - t)), lineWidth: 0.048)
            }
        }
        if !flight.isUndo, let group = flight.slide.state.pressure, group != flight.origin.pressure {
            let t = phase((elapsed - flight.timing.playerImpactTime) / 0.14)
            for (gate, key) in course.gates where key == group && t > 0 && t < 1 {
                let edge = Path(roundedRect: grid.center(gate).box(tile * (0.82 + 0.3 * t)), cornerRadius: tile * 0.2)
                c.stroke(edge, with: .color(.mintIce.opacity(1 - t)), lineWidth: tile * 0.05)
            }
        }
    }

    private func gust(_ c: GraphicsContext, t: CGFloat) {
        for i in -1...1 {
            let offset = CGFloat(i) * 0.2
            let lead = 0.18 - t * (i == 0 ? 1.75 : 1.42)
            var breeze = Path()
            breeze.move(to: CGPoint(x: offset * 1.6, y: lead + 0.96))
            breeze.addCurve(to: CGPoint(x: offset * 1.4, y: lead),
                            control1: CGPoint(x: offset - 0.14, y: lead + 0.55),
                            control2: CGPoint(x: offset + 0.18, y: lead + 0.42))
            let power = sin(.pi * t)
            c.stroke(breeze, with: .color(.cyan.opacity(0.80 * power)),
                     style: StrokeStyle(lineWidth: 0.09, lineCap: .round))
            c.stroke(breeze, with: .color(.white.opacity(power)),
                     style: StrokeStyle(lineWidth: 0.046, lineCap: .round))
        }
    }

    private func fissures(_ c: GraphicsContext, t: CGFloat) {
        let length = phase(t * 1.9)
        for i in 0..<6 {
            var shard = c
            shard.rotate(by: .degrees(60 * Double(i) + 15))
            var path = Path()
            path.move(to: .zero)
            path.addLine(to: CGPoint(x: 0.05 * length, y: 0.18 * length))
            path.addLine(to: CGPoint(x: -0.02 * length, y: 0.24 * length))
            path.addLine(to: CGPoint(x: 0.115 * length, y: 0.46 * length))
            shard.stroke(path, with: .color(.polar.opacity(0.78 * (1 - t))), lineWidth: 0.044)
            shard.stroke(path, with: .color(.white.opacity(1 - t)), lineWidth: 0.018)
        }
    }

    func shimmer(_ c: GraphicsContext, cell: Square, from skater: CGPoint, t: CGFloat) {
        let center = grid.center(cell)
        var flash = c
        flash.opacity = 0.82 * sin(.pi * t)
        flash.blendMode = .plusLighter
        flash.clip(to: Path(CGRect(x: center.x + (t - 0.65) * tile, y: center.y - tile / 2,
                                   width: 0.32 * tile, height: tile)))
        flash.sprite("blocker-stone-v1", at: center, size: tile)
        let contact = center.towards(skater, 0.34)
        for i in 0..<9 {
            let angle = CGFloat(i) * 2.40
            let radius = tile * (0.13 + sqrt(t) * (i.isMultiple(of: 2) ? 0.67 : 0.44))
            var chip = c
            chip.translateBy(x: contact.x + cos(angle) * radius, y: contact.y + sin(angle) * radius + tile * t * t * 0.27)
            chip.rotate(by: .radians(angle + 4 * t))
            let edge = tile * (1 - t) * 0.14
            let shape = Path(CGRect(x: -0.32 * edge, y: -0.5 * edge, width: edge * 0.64, height: edge))
            chip.fill(shape, with: .color(i.isMultiple(of: 2) ? .white : .cyan))
            chip.stroke(shape, with: .color(.blue.opacity(1 - t)), lineWidth: 0.8)
        }
    }

    func flurry(_ c: GraphicsContext, at point: CGPoint, t: CGFloat) {
        for i in 0..<14 {
            let x = CGFloat(i) / 6.5 - 1
            let h: CGFloat = i.isMultiple(of: 3) ? 0.50 : 0.32
            let p = CGPoint(x: point.x + tile * x * (0.38 + t * 0.49),
                            y: point.y + tile * (0.24 - sin(.pi * t) * h))
            c.fill(Path(ellipseIn: p.box(tile * (0.08 + 0.15 * t))),
                   with: .color(.white.opacity(1 - t)))
        }
    }
}
