import AppKit

let _ = NSApplication.shared
let test = CommandLine.arguments.contains("--test")
let face = Face()
let track = Track(title:"Midnight City",artist:"M83",album:"Hurry Up, We're Dreaming",artwork:"",duration:243)
let playing = Playback(connection:.ready,track:track,playing:true,volume:45,position:82,measured:ProcessInfo.processInfo.systemUptime)
func png(_ file: String, _ w: Int, _ h: Int, draw: () -> Void) throws {
    let bm = NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:w,pixelsHigh:h,bitsPerSample:8,
        samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
    let ctx = NSGraphicsContext(bitmapImageRep:bm)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(cgContext:ctx.cgContext,flipped:true)
    ctx.cgContext.translateBy(x:0,y:CGFloat(h))
    ctx.cgContext.scaleBy(x:1,y:-1)
    draw()
    NSGraphicsContext.restoreGraphicsState()
    try bm.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:file))
}

func transform(_ x: CGFloat, _ y: CGFloat, _ scale: CGFloat) {
    let t = NSAffineTransform()
    t.translateX(by:x,yBy:y)
    t.scale(by:scale)
    t.concat()
}

func render(_ face:Face, _ p:Playback, _ vol:Int? = nil) {
    face.shell()
    face.display(p,image:nil,battery:83,volume:vol,seek:nil,offset:0)
}

if test {
    precondition(face.button(at:P(x:128,y:300)) == .center)
    precondition(face.button(at:P(x:60,y:300)) == .back)
    precondition(face.button(at:P(x:191,y:300)) == .next)
    precondition(face.button(at:P(x:128,y:235)) == .menu)
    precondition(face.button(at:P(x:128,y:365)) == .play)
    precondition(face.button(at:P(x:100,y:150)) == .scrub)
    precondition(face.button(at:P(x:90,y:60)) == .screen)
    precondition(Face.fraction(P(x:128,y:150)) == 0.5)
    precondition(Face.fraction(P(x:-12,y:150)) == 0)
    precondition(Face.fraction(P(x:290,y:150)) == 1)
    precondition(Playback.time(65) == "1:05")
    precondition(playing.elapsed(at:playing.measured+5) == 87)
    precondition(playing.elapsed(at:playing.measured+500) == 243)
    var paused = playing
    paused.playing = false
    paused.track?.title = "A very long song title that won't fit"
    paused.track?.artist = "Artist featuring another artist"
    precondition(paused.elapsed(at:paused.measured+12) == 82)
    try png(".build/preview.png", 1104, 868) {
        NSColor(white:0.26,alpha:1).setFill()
        R(x:0,y:0,width:1104,height:868).fill()
        transform(20,20,2)
        let player = PlayerView(frame:R(origin:.zero,size:face.size))
        player.player = playing
        player.draw(player.bounds)
        transform(276,0,1)
        render(Face(compact:true,dark:true),paused,62)
        transform(0,213,1)
        render(Face(compact:true,dark:true),Playback(connection:.denied))
    }
    func radial(_ angle: Double) -> P {
        P(x:128+65*cos(angle),y:300+65*sin(angle))
    }
    var wheel = WheelGesture(point:radial(0),elapsed:60,duration:180)
    wheel.update(radial(0.01))
    precondition(!wheel.active)
    wheel.update(radial(.pi/2))
    precondition(abs(wheel.target-105)<0.001)
    wheel.update(radial(.pi))
    wheel.update(radial(.pi*1.1))
    precondition(abs(wheel.target-159)<0.001)
    wheel.update(radial(.pi))
    precondition(abs(wheel.target-150)<0.001)
    wheel.update(Face.wheel)
    wheel.update(radial(0))
    precondition(abs(wheel.target-150)<0.001)
    wheel.update(radial(.pi/2))
    precondition(wheel.target <= 180 && wheel.target >= 179)
    wheel.update(radial(0))
    precondition(abs(wheel.target-134.9)<0.001)
    var volume = WheelGesture(point:radial(0),elapsed:90,duration:100,isVolume:true)
    volume.update(radial(.pi/2))
    precondition(volume.target == 100)
    volume.update(radial(0))
    precondition(volume.target == 85)
    var line = TouchCircle(.zero)
    for i in 1...80 { precondition(line.sample(P(x:i*2,y:i)) == nil) }
    for direction in [-1.0,1.0] {
        var touch = TouchCircle(radial(0))
        var turn: WheelGesture?
        for i in 1...80 {
            if let point = touch.sample(radial(direction*Double(i)*0.05)) {
                if turn == nil { turn = WheelGesture(point:point,elapsed:50,duration:100,isVolume:true) }
                turn?.update(point)
            }
        }
        precondition(((turn?.target ?? 50)-50)*direction > 20)
    }
    let controls = PlayerView(frame:R(origin:.zero,size:face.size))
    controls.player = playing
    controls.toggleSeek()
    precondition(controls.seeking && !controls.face.compact)
    controls.toggleSeek()
    precondition(!controls.seeking)
    var demo = WheelGesture(point:radial(-.pi/2),elapsed:82,duration:243)
    demo.update(radial(-0.55))
    try png(".build/wheel.png",1056,828) {
        transform(0,0,2)
        render(face,playing,68)
        face.trackingWheel(playing,gesture:volume,seek:nil,volume:68)
        transform(272,0,1)
        let dark = Face(dark:true)
        dark.shell()
        dark.display(playing,image:nil,battery:94,volume:nil,seek:demo.target,offset:0)
        dark.trackingWheel(playing,gesture:demo,seek:demo.target)
    }
    print("Touch circles, straight motion, volume, seek mode, wheel limits, playback and rendering passed.")
} else if CommandLine.arguments.contains("--web") {
    for dark in [true,false] {
        let finish = dark ? "graphite" : "silver"
        try png("web/\(finish).png",768,1242) {
            transform(0,0,3)
            Face(dark:dark).shell()
        }
    }
} else {
    for n in [16,32,128,256,512] {
        for factor in [1,2] {
            let pixels = n*factor
            let suffix = factor == 1 ? "" : "@2x"
            try png(".build/Clickwheel.iconset/icon_\(n)x\(n)\(suffix).png",pixels,pixels) {
                let s = CGFloat(pixels)/1024
                transform(0,0,s)
                let box = NSBezierPath(roundedRect:R(x:100,y:100,width:824,height:824),xRadius:184,yRadius:184)
                NSGraphicsContext.saveGraphicsState()
                let shadow = NSShadow()
                shadow.shadowOffset = NSSize(width:0,height:-12*s)
                shadow.shadowBlurRadius = 18*s
                shadow.shadowColor = NSColor.black.withAlphaComponent(0.35)
                shadow.set()
                NSColor.black.setFill()
                box.fill()
                NSGraphicsContext.restoreGraphicsState()
                NSGradient(colors:[NSColor(red:0.31,green:0.68,blue:1,alpha:1),
                                    NSColor(red:0.04,green:0.27,blue:0.77,alpha:1)])!.draw(in:box,angle:64)
                transform(308,181,1.6)
                face.shell()
                NSGradient(colors:[NSColor.white,NSColor(white:0.85,alpha:1)])!.draw(in:Face.lcd,angle:90)
                let attrs: [NSAttributedString.Key:Any] = [.font:NSFont.systemFont(ofSize:110,weight:.bold),.foregroundColor:NSColor.systemBlue]
                let music = "♫" as NSString
                let size = music.size(withAttributes:attrs)
                music.draw(at:P(x:128-size.width/2,y:97-size.height/2),withAttributes:attrs)
            }
        }
    }
}
