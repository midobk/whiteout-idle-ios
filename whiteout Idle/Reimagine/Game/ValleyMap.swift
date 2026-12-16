import SwiftUI

struct ValleyMap: View {
    let chief: V2
    let travel: (YardSite) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var selected: YardSite?

    private let ink = Color(hex: 0x102F41)
    private let gold = Color(hex: 0xFFD168)
    private let blue = Color(hex: 0x1766EE)

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Valley map").font(.system(.title2, design: .rounded).weight(.heavy))
                Spacer()
                Circle().fill(blue).frame(width: 11, height: 11)
                    .overlay(Circle().stroke(.white, lineWidth: 2))
                Text("You").font(.footnote.bold())
                Button { dismiss() } label: {
                    Image(systemName: "xmark").font(.headline)
                        .frame(width: 44, height: 44)
                        .background(.white.opacity(0.12), in: Circle())
                }.accessibilityLabel("Close map")
            }
            .padding(.horizontal, 16).padding(.vertical, 12)
            GeometryReader { proxy in
                let size = CGSize(width: max(336, proxy.size.width), height: max(492, proxy.size.height))
                ScrollView([.horizontal, .vertical], showsIndicators: false) {
                    chart(size).frame(width: size.width, height: size.height)
                }
            }
            HStack {
                if let selected {
                    Label(selected.title, systemImage: selected.icon)
                        .font(.headline).lineLimit(nil).fixedSize(horizontal: false, vertical: true)
                    Spacer()
                    Button {
                        travel(selected)
                        dismiss()
                    } label: {
                        Label("Travel", systemImage: "location.fill")
                            .font(.headline).padding(.horizontal, 20).frame(minHeight: 46)
                            .foregroundStyle(ink).background(gold, in: Capsule())
                    }
                } else {
                    Label("Tap a station to plan your trip", systemImage: "hand.tap.fill")
                        .font(.subheadline.bold()).frame(maxWidth: .infinity)
                }
            }.frame(minHeight: 46).padding(14)
        }
        .foregroundStyle(.white).buttonStyle(.plain).background(ink.ignoresSafeArea())
    }

    private struct Pin: Identifiable {
        let id: YardSite
        let origin: CGPoint
        let center: CGPoint
    }

    // Preserve the actual trail junctions when labels need extra room on smaller phones.
    private func pins(_ size: CGSize, camp: CGPoint, project: (V2) -> CGPoint) -> [Pin] {
        var occupied = [CGRect(x: camp.x - 25, y: camp.y - 22, width: 50, height: 44),
                        CGRect(x: size.width - 42, y: 0, width: 42, height: 54)]
        return YardSite.layout.map { site in
            let p = project(site.point)
            var best = p
            var cost = CGFloat.infinity
            for y in stride(from: CGFloat(26), through: size.height - 26, by: 4) {
                for x in stride(from: CGFloat(44), through: size.width - 44, by: 4) {
                    let distance = hypot(x - p.x, y - p.y)
                    guard distance < cost else { continue }
                    let rect = CGRect(x: x - 42, y: y - 25, width: 84, height: 50)
                    if !occupied.contains(where: { $0.intersects(rect) }) {
                        best = CGPoint(x: x, y: y)
                        cost = distance
                    }
                }
            }
            occupied.append(CGRect(x: best.x - 42, y: best.y - 25, width: 84, height: 50))
            return Pin(id: site, origin: p, center: best)
        }
    }

    private func chart(_ size: CGSize) -> some View {
        func project(_ p: V2) -> CGPoint {
            CGPoint(x: 26 + CGFloat(p.x - 13) / 59 * (size.width - 68),
                    y: 37 + CGFloat(p.y + 42) / 80 * (size.height - 74))
        }
        let camp = project(V2(13.6, 8))
        let markers = pins(size, camp: camp, project: project)
        let here = project(chief)
        return ZStack {
            Canvas { context, bounds in
                terrain(&context, bounds, project: project)
                var roads = Path()
                for trail in WorldLayout.trails {
                    roads.addLines(trail.map(project))
                }
                context.stroke(roads, with: .color(.white), style: StrokeStyle(lineWidth: 9, lineCap: .round, lineJoin: .round))
                context.stroke(roads, with: .color(Color(hex: 0xBF9166)), style: StrokeStyle(lineWidth: 3, lineCap: .round, dash: [4, 5]))
                for pin in markers {
                    var line = Path()
                    line.move(to: pin.origin)
                    line.addLine(to: pin.center)
                    context.stroke(line, with: .color(ink.opacity(0.65)), lineWidth: 1.5)
                    context.fill(Path(ellipseIn: CGRect(x: pin.origin.x - 3, y: pin.origin.y - 3, width: 6, height: 6)), with: .color(ink))
                }
            }
            VStack(spacing: 1) {
                Text("N").font(.caption.bold())
                Image(systemName: "location.north.fill").font(.title3)
            }.foregroundStyle(ink).position(x: size.width - 23, y: 28).accessibilityHidden(true)
            VStack(spacing: 0) {
                Image(systemName: "tent.fill").font(.title2)
                Text("Camp").font(.caption.bold())
            }.foregroundStyle(ink).position(camp)
            ForEach(markers) { pin in
                marker(pin.id).position(pin.center)
            }
            Circle().fill(blue).frame(width: 12, height: 12)
                .overlay(Circle().stroke(.white, lineWidth: 2))
                .shadow(color: ink.opacity(0.45), radius: 3)
                .position(x: min(size.width - 9, max(9, here.x)), y: min(size.height - 9, max(9, here.y)))
                .allowsHitTesting(false).accessibilityLabel("Your position")
        }
    }

    private func marker(_ site: YardSite) -> some View {
        let active = selected == site
        return Button { selected = site } label: {
            VStack(spacing: -1) {
                Image(systemName: site.icon).font(.system(size: 15, weight: .bold))
                    .frame(width: 30, height: 30)
                    .background(active ? gold : ink, in: Circle())
                    .overlay(Circle().stroke(.white, lineWidth: 2))
                Text(site.title).font(.system(size: 11, weight: .bold, design: .rounded))
                    .lineLimit(nil).fixedSize(horizontal: false, vertical: true).multilineTextAlignment(.center)
                    .padding(.horizontal, 5).frame(minHeight: 17)
                    .background(active ? gold : ink, in: Capsule())
            }
            .foregroundStyle(active ? ink : .white)
            .frame(width: 82).frame(minHeight: 48).contentShape(Rectangle())
            .shadow(color: ink.opacity(0.22), radius: 2, y: 2)
        }.accessibilityLabel(site.title).accessibilityAddTraits(active ? .isSelected : [])
    }

    private func terrain(_ context: inout GraphicsContext, _ size: CGSize, project: (V2) -> CGPoint) {
        let w = size.width, h = size.height
        context.fill(Path(CGRect(origin: .zero, size: size)), with: .linearGradient(
            Gradient(colors: [Color(hex: 0xB4DCE7), Color(hex: 0xECF8F4), Color(hex: 0xD2EDEC)]),
            startPoint: .zero, endPoint: CGPoint(x: w, y: h)))
        // Nested, gently irregular contour lines around each landform.
        func contour(_ x: CGFloat, _ y: CGFloat, _ rx: CGFloat, _ ry: CGFloat) -> Path {
            var path = Path()
            for i in 0...100 {
                let a = CGFloat(i) * .pi / 50
                let r = 1 + 0.09 * sin(3 * a) + 0.06 * cos(5 * a)
                let point = CGPoint(x: w * (x + rx * r * cos(a)), y: h * (y + ry * r * sin(a)))
                if i == 0 { path.move(to: point) } else { path.addLine(to: point) }
            }
            path.closeSubpath()
            return path
        }
        let hills: [(CGFloat, CGFloat)] = [(0.16, 0.19), (0.84, 0.12), (0.28, 0.94)]
        for (x,y) in hills {
            for i in 0..<6 {
                let radius = 0.39 - CGFloat(i) * 0.055
                let path = contour(x, y, radius, radius * 0.78)
                let shade = x > 0.5 ? Color(hex: 0x5278A1) : Color(hex: 0x288D75)
                context.fill(path, with: .color(shade.opacity(0.055)))
                context.stroke(path, with: .color(.white.opacity(0.52)), lineWidth: 1)
            }
        }
        let lake = contour(0.85, 0.87, 0.19, 0.14)
        context.stroke(lake, with: .color(.white), lineWidth: 9)
        context.fill(lake, with: .linearGradient(Gradient(colors: [Color(hex: 0x58ADCD), Color(hex: 0xA3E6EF)]),
                                                startPoint: CGPoint(x: w, y: h * 0.72), endPoint: CGPoint(x: w, y: h)))
        for i in 0..<9 {
            let x = w * 0.73 + CGFloat(i * 27 % 64)
            let y = h * 0.81 + CGFloat(i) * 8
            var glint = Path()
            glint.move(to: CGPoint(x: x, y: y))
            glint.addLine(to: CGPoint(x: x + 15, y: y - 3))
            context.stroke(glint, with: .color(.white.opacity(0.7)), lineWidth: 2)
        }
        for i in 0..<7 {
            let x = w * (0.47 + CGFloat(i) * 0.08)
            let y = h * 0.07 + CGFloat(i * 17 % 29)
            let peak = CGPoint(x: x, y: y - 44)
            var mountain = Path()
            mountain.addLines([CGPoint(x: x - 31, y: y), peak, CGPoint(x: x + 31, y: y)])
            context.fill(mountain, with: .color(Color(hex: 0x86AABD)))
            var cap = Path()
            cap.addLines([CGPoint(x: x - 14, y: y - 24), peak, CGPoint(x: x + 14, y: y - 24),
                          CGPoint(x: x + 5, y: y - 28), CGPoint(x: x, y: y - 21), CGPoint(x: x - 6, y: y - 27)])
            context.fill(cap, with: .color(.white))
        }
        for tree in WorldLayout.trees {
            let point = project(tree)
            let x = point.x, y = point.y
            for level in 0...2 {
                let r = CGFloat(6 - level)
                let base = y - CGFloat(level) * 4
                var branches = Path()
                branches.addLines([CGPoint(x: x - r, y: base), CGPoint(x: x, y: base - 10), CGPoint(x: x + r, y: base)])
                context.fill(branches, with: .color(level == 2 ? .white : Color(hex: 0x438780)))
            }
        }
    }
}
