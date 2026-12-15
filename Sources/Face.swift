import AppKit

typealias R = NSRect
typealias P = NSPoint

private func ink(_ rgb: Int, _ alpha: CGFloat = 1) -> NSColor {
    NSColor(srgbRed: CGFloat(rgb >> 16) / 255, green: CGFloat((rgb >> 8) & 255) / 255,
            blue: CGFloat(rgb & 255) / 255, alpha: alpha)
}

private func gradient(_ rect: R, _ colors: [Int], _ radius: CGFloat = 0, angle: CGFloat = 90) {
    let path = NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius)
    NSGradient(colors: colors.map { ink($0) })!.draw(in: path, angle: angle)
}

private func fill(_ rect: R, _ color: NSColor, _ radius: CGFloat = 0) {
    color.setFill()
    NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius).fill()
}

private func label(_ text: String, _ rect: R, size: CGFloat, weight: NSFont.Weight = .medium,
                   color: Int = 0x191d24, align: NSTextAlignment = .left, mono: Bool = false) {
    let style = NSMutableParagraphStyle()
    style.alignment = align
    style.lineBreakMode = .byTruncatingTail
    let font = mono ? NSFont.monospacedDigitSystemFont(ofSize: size, weight: weight)
                    : NSFont.systemFont(ofSize: size, weight: weight)
    (text as NSString).draw(in: rect, withAttributes: [.font: font, .paragraphStyle: style, .foregroundColor: ink(color)])
}

private func triangle(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat, _ color: NSColor) {
    let path = NSBezierPath()
    path.move(to: P(x: x, y: y - height / 2))
    path.line(to: P(x: x + width, y: y))
    path.line(to: P(x: x, y: y + height / 2))
    path.close()
    color.setFill()
    path.fill()
}

private func circle(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat) -> R {
    R(x: x-r, y: y-r, width: r*2, height: r*2)
}

enum Button { case menu, back, next, play, center, screen, scrub, drag }

struct Face {
    static let lcd = R(x: 18, y: 18, width: 220, height: 165)
    static let wheel = P(x: 128, y: 300)
    static let rail = R(x: 29, y: 146, width: 198, height: 9)
    var compact = false
    var dark = false
    var size: NSSize { NSSize(width: 256, height: compact ? 201 : 414) }

    func button(at point: P) -> Button {
        if Self.rail.insetBy(dx: -5, dy: -7).contains(point) { return .scrub }
        if Self.lcd.contains(point) { return .screen }
        let x = point.x - Self.wheel.x, y = point.y - Self.wheel.y
        let radius = hypot(x, y)
        if compact || radius > 96 { return .drag }
        if radius <= 35 { return .center }
        if abs(x) > abs(y) { return x < 0 ? .back : .next }
        return y < 0 ? .menu : .play
    }

    static func fraction(_ point: P) -> Double {
        min(1, max(0, (point.x - rail.minX) / rail.width))
    }

    // Draw the metal and wheel once per finish and backing scale.
    func shell() {
        let body = R(origin: .zero, size: size)
        gradient(body, [0x46494d,0x92969b,0x34383c], 24)
        gradient(body.insetBy(dx: 0.8, dy: 0.8), dark
            ? [0xb8bdc6,0x4c5056,0x24272b,0x545961]
            : [0xffffff,0xd2d4d5,0xa6a9af,0x85888d], 23.5, angle: 75)
        gradient(body.insetBy(dx: 2.2, dy: 2.2), dark
            ? [0x56595d,0x414447,0x333639,0x42454a]
            : [0xf5f6f6,0xe4e6e8,0xc9cdd1,0xdfe1e3], 22, angle: 38)
        NSGraphicsContext.saveGraphicsState()
        NSBezierPath(roundedRect: body.insetBy(dx: 2.5, dy: 2.5), xRadius: 22, yRadius: 22).addClip()
        var seed: UInt32 = 1291
        func noise() -> CGFloat {
            seed = seed &* 1664525 &+ 1013904223
            return CGFloat(seed >> 16) / 65536
        }
        for _ in 0..<5500 {
            let line = R(x: noise() * 300 - 50, y: noise() * body.height, width: noise() * 85, height: 0.35)
            ink(noise() > 0.5 ? 0xffffff : 0, noise() * 0.043).setFill()
            line.fill()
        }
        NSGraphicsContext.restoreGraphicsState()
        gradient(Self.lcd.insetBy(dx: -9, dy: -9), [0x6e7174,0xf9fafb], 11)
        gradient(Self.lcd.insetBy(dx: -8, dy: -8), [0x0b0c0d,0x202124,0x090909], 10)
        fill(Self.lcd.insetBy(dx: -1.5, dy: -1.5), .black, 3)
        guard !compact else { return }
        gradient(circle(128,300,97), dark ? [0x111214,0x868a8d] : [0x898c91,0xffffff], 97)
        gradient(circle(128,300,95.8), dark ? [0x101113,0x282a2e] : [0xbfc1c3,0xe0e1e3], 95.8)
        gradient(circle(128,300,95), dark ? [0x2c2e32,0x1b1d20] : [0xffffff,0xedeff1], 95, angle: 60)
        let marking = dark ? 0xe1e3e5 : 0x747780
        let paint = ink(marking)
        label("MENU", R(x: 84,y: 226,width: 88,height: 22), size: 15, weight: .bold, color: marking, align: .center)
        for d: CGFloat in [-1,1] {
            let x = 128 + d * 65
            triangle(x - d * 12, 300, d * 10, 14, paint)
            triangle(x - d * 2.5, 300, d * 10, 14, paint)
            fill(R(x: x + d * 9.5 - 1.5,y: 293,width: 3,height: 14), paint, 0.65)
        }
        triangle(116,365,11,14,paint)
        for x in [129,136] { fill(R(x: x,y: 358,width: 4,height: 14), paint, 0.6) }
        gradient(circle(128,300,36.8), dark ? [0x050608,0x505255] : [0x999ca1,0xffffff],36.8)
        drawCenter(false)
    }

    func drawCenter(_ down: Bool) {
        gradient(circle(128,300,35.5), dark ? [0x131519,0x26282c] : [0x92959a,0xc3c7ca],35.5)
        gradient(circle(128,down ? 301 : 300,34.6), dark ? [0x5b5e63,0x373a3e] : [0xf6f7f8,0xc5c9ce],34.6,angle: 56)
        if down { fill(circle(128,300,35), ink(0,0.08),35) }
    }

    func display(_ playback: Playback, image: NSImage?, battery: Int?, volume: Int?, seek: Double?, offset: CGFloat, seeking: Bool = false) {
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        NSBezierPath(roundedRect: Self.lcd, xRadius: 2, yRadius: 2).addClip()
        gradient(Self.lcd, [0xffffff,0xfdfdfe,0xeff2f6])
        gradient(R(x:18,y:18,width:220,height:23),[0xf6f8fa,0xc3cbd5])
        fill(R(x:18,y:40,width:220,height:1),ink(0x8993a0))
        let header = volume != nil ? "Volume" : (seeking || seek != nil) ? "Seeking" : (playback.track == nil ? "Spotify" : (playback.playing ? "Now Playing" : "Paused"))
        label(header,R(x:50,y:22,width:156,height:18),size:13,weight:.bold,align:.center)
        if playback.playing {
            triangle(28,29.5,10,12,ink(0x2078d5))
        } else if playback.track != nil {
            for x in [28,34] { fill(R(x:x,y:24,width:3,height:11),ink(0x2078d5),0.4) }
        } else {
            label("♫",R(x:27,y:20,width:20,height:19),size:14,weight:.bold,color:0x2871bf)
        }
        if let battery {
            fill(R(x:207,y:24,width:20,height:10),ink(0x47515a),2)
            fill(R(x:227,y:27,width:2,height:4),ink(0x47515a),0.8)
            fill(R(x:208,y:25,width:18,height:8),.white,1)
            let w = max(1, 17 * CGFloat(battery) / 100)
            gradient(R(x:208.5,y:25.5,width:w,height:7),battery < 15
                     ? [0xff8981,0xd12c26] : [0xa5e96c,0x42a023],0.7)
        }
        guard let song = playback.track else {
            let title: String, hint: String
            switch playback.connection {
            case .closed: title = "Spotify is closed"; hint = "Click to open Spotify"
            case .denied: title = "Allow Spotify control"; hint = "Click for Automation settings"
            case .offline: title = "Waiting for Spotify"; hint = "Click to retry"
            case .empty: title = "No track selected"; hint = "Choose a song in Spotify"
            default: title = "Connecting…"; hint = "Waiting for Spotify"
            }
            drawCover(nil, in: R(x:101,y:55,width:54,height:54))
            label(title,R(x:20,y:117,width:216,height:23),size:15,weight:.bold,align:.center)
            label(hint,R(x:20,y:140,width:216,height:20),size:12,color:0x435975,align:.center)
            return
        }

        let art = R(x:29,y:51,width:79,height:79)
        fill(art.offsetBy(dx:0,dy:1.5).insetBy(dx:-1,dy:-1),ink(0,0.11),1)
        drawCover(image,in:art)
        NSGraphicsContext.saveGraphicsState()
        R(x:29,y:132,width:79,height:11).clip()
        let flip = NSAffineTransform()
        flip.translateX(by:0,yBy:262)
        flip.scaleX(by:1,yBy:-1)
        flip.concat()
        drawCover(image,in:art)
        NSGraphicsContext.restoreGraphicsState()
        NSGradient(colors:[ink(0xf5f7fa,0.68),ink(0xf5f7fa)])!.draw(in:R(x:29,y:132,width:79,height:11),angle:90)
        NSGraphicsContext.saveGraphicsState()
        R(x:118,y:50,width:112,height:82).clip()
        for (i,text) in [song.title,song.artist,song.album].enumerated() {
            let font = [NSFont.boldSystemFont(ofSize:15), .systemFont(ofSize:13,weight:.medium), .systemFont(ofSize:12)][i]
            let width = ceil((text as NSString).size(withAttributes:[.font:font]).width)
            let excess = max(0,width-111)
            let start = offset > 0 ? min(excess,offset) : 0
            label(text,R(x:118-start,y:[63,85,104][i],width:offset > 0 ? max(112,width+2) : 112,height:20),
                  size: font.pointSize,weight:[.bold,.medium,.regular][i],color:[0x101317,0x252b34,0x59616c][i])
        }
        NSGraphicsContext.restoreGraphicsState()

        let elapsed = seek ?? playback.elapsed()
        let fraction = volume.map { Double($0)/100 } ?? (song.duration > 0 ? elapsed/song.duration : 0)
        let rail = Self.rail
        gradient(rail,[0x939ca7,0xd5dce3],4.5)
        gradient(rail.insetBy(dx:0.8,dy:0.8),[0xd0d6dd,0xf3f5f8],3.8)
        if fraction > 0 {
            NSGraphicsContext.saveGraphicsState()
            R(x:29,y:146,width:198*min(1,fraction),height:9).clip()
            gradient(rail,[0x2d78c2,0x14559c],4.5)
            gradient(rail.insetBy(dx:0.8,dy:0.8),[0x9ad9ff,0x4baaff,0x2684e0,0x4198f4],3.8)
            NSGraphicsContext.restoreGraphicsState()
        }
        if (seeking || seek != nil) && volume == nil {
            let x = rail.minX + rail.width * min(1,max(0,fraction))
            let diamond = NSBezierPath()
            diamond.move(to:P(x:x,y:143))
            diamond.line(to:P(x:x+6,y:150.5))
            diamond.line(to:P(x:x,y:158))
            diamond.line(to:P(x:x-6,y:150.5))
            diamond.close()
            ink(0x185fa8).setFill()
            diamond.fill()
            diamond.lineWidth = 1.3
            NSColor.white.setStroke()
            diamond.stroke()
        }
        let left = volume == nil ? Playback.time(elapsed) : "Volume"
        let right = volume.map { "\($0)%" } ?? ("−" + Playback.time(ceil(max(0,song.duration-elapsed))))
        label(left,R(x:29,y:158,width:95,height:19),size:11.5,weight:.semibold,mono:true)
        label(right,R(x:130,y:158,width:97,height:19),size:11.5,weight:.semibold,align:.right,mono:true)
    }

    private func drawCover(_ image: NSImage?, in rect: R) {
        if let image {
            image.draw(in:rect,from:.zero,operation:.sourceOver,fraction:1,respectFlipped:true,hints:[.interpolation:NSImageInterpolation.high.rawValue])
        } else {
            gradient(rect,[0x203957,0x395e9e,0x87b0ef],3,angle:66)
            let r = rect.width * 0.39
            for (size, color) in [(1.0,0x101620),(0.91,0x2e3542),(0.86,0x151a23),(0.73,0x252a38),(0.69,0x141926),(0.41,0xfda46f),(0.1,0x172032)] {
                fill(circle(rect.midX,rect.midY,r * size),ink(color),r * size)
            }
        }
    }
}

// Use an unwrapped angular difference so crossing the left edge is seamless.
// A pass through the center disengages the wheel until the pointer returns.
struct WheelGesture {
    let duration: Double
    let isVolume: Bool
    let start: Double
    private(set) var target: Double
    private(set) var angle: Double
    private(set) var active = false
    private var engaged = true
    private var accumulated = 0.0

    init(point: P, elapsed: Double, duration: Double, isVolume: Bool = false) {
        self.isVolume = isVolume
        self.duration = duration
        start = elapsed
        target = elapsed
        angle = atan2(point.y - Face.wheel.y, point.x - Face.wheel.x)
    }

    mutating func update(_ point: P) {
        let x = point.x - Face.wheel.x, y = point.y - Face.wheel.y
        guard hypot(x,y) > 33 else { engaged = false; return }
        let next = atan2(y,x)
        let change = next - angle
        angle = next
        guard engaged else { engaged = true; return }
        turn(atan2(sin(change),cos(change)))
    }

    private mutating func turn(_ delta: Double) {
        accumulated += delta
        if !active && abs(accumulated) < 0.045 { return }
        active = true
        let step = (isVolume ? 60 : min(240, duration)) * accumulated / (2 * .pi)
        target = min(isVolume ? 100 : max(0, duration - 0.1), max(0, target + step))
        accumulated = 0
    }
}

extension Face {
    // Thin elapsed-time ring around the select button. While dragging, the
    // outer light tracks the finger independently from the song position.
    func trackingWheel(_ p: Playback, gesture: WheelGesture?, seek: Double?, volume: Int? = nil, seeking: Bool = false) {
        guard !compact, let song = p.track, song.duration > 0 else { return }
        let elapsed = seek ?? p.elapsed()
        let progress = volume.map { Double($0)/100 } ?? min(1,max(0,elapsed/song.duration))
        let active = gesture?.active == true
        let blue = ink(dark ? 0x68c2ff : 0x2588e4)
        func at(_ radians: CGFloat, _ radius: CGFloat) -> P {
            P(x:128+cos(radians)*radius,y:300+sin(radians)*radius)
        }
        func arc(_ radius: CGFloat, _ from: CGFloat, _ through: CGFloat, _ width: CGFloat, _ color:NSColor) {
            let path = NSBezierPath()
            path.appendArc(withCenter:Self.wheel,radius:radius,startAngle:from,endAngle:through,clockwise:false)
            path.lineWidth = width
            path.lineCapStyle = .round
            color.setStroke()
            path.stroke()
        }
        arc(41,-90,270,2.4,ink(dark ? 0x474a50 : 0xd8dce1))
        if progress > 0 { arc(41,-90,360*progress-90,2.5,blue) }
        let position = at(progress * 2 * .pi - .pi/2,41)
        fill(circle(position.x,position.y,2.6),blue,2.6)
        if let volume {
            centerText("\(volume)%", subtitle:"Volume")
        } else if seeking && !active {
            centerText(Playback.time(elapsed), subtitle:"Seek")
        }
        guard let gesture, active else { return }
        for n in 0..<60 {
            let a = CGFloat(n) * .pi / 30
            let path = NSBezierPath()
            path.move(to:at(a,n%5 == 0 ? 84 : 86.5))
            path.line(to:at(a,90))
            path.lineWidth = n%5 == 0 ? 1.6 : 1
            ink(dark ? 0xffffff : 0x1a2838,n%5 == 0 ? 0.42 : 0.18).setStroke()
            path.stroke()
        }
        let dot = at(gesture.angle,87)
        fill(circle(dot.x,dot.y,9),blue.withAlphaComponent(0.16),9)
        fill(circle(dot.x,dot.y,5.8),.white,5.8)
        fill(circle(dot.x,dot.y,4.5),blue,4.5)
        guard volume == nil else { return }
        let time = Playback.time(elapsed)
        let amount = Int(elapsed) - Int(gesture.start)
        let diff = (amount < 0 ? "−" : "+") + Playback.time(Double(abs(amount)))
        centerText(time,subtitle:diff)
    }

    private func centerText(_ time:String, subtitle diff:String) {
        label(time,R(x:96,y:282,width:64,height:23),size:time.count > 5 ? 14 : 17,weight:.bold,
              color:dark ? 0xffffff : 0x192838,align:.center,mono:true)
        label(diff,R(x:98,y:304,width:60,height:16),size:11,weight:.semibold,
              color:dark ? 0x9bd3ff : 0x145ca3,align:.center,mono:true)
    }
}
