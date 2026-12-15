import AppKit

// Track one finger in physical trackpad coordinates, independent of cursor
// acceleration. Wait for a deliberate arc before changing playback.
struct TouchCircle {
    private var samples: [P]
    private(set) var center: P?
    private var radius: CGFloat = 0

    init(_ point: P) { samples = [point] }

    mutating func sample(_ point: P) -> P? {
        if center == nil {
            guard let last = samples.last, hypot(point.x-last.x,point.y-last.y) >= 1.5 else { return nil }
            samples.append(point)
            if samples.count > 80 { samples.removeFirst() }
            guard samples.count >= 7 else { return nil }
            let a = samples[0], b = samples[samples.count/2]
            let u = P(x:b.x-a.x,y:b.y-a.y), v = P(x:point.x-a.x,y:point.y-a.y)
            let det = 2 * (u.x*v.y-u.y*v.x)
            guard abs(det) > 1 else { return nil }
            let uu = u.x*u.x + u.y*u.y, vv = v.x*v.x + v.y*v.y
            let c = P(x:a.x + (uu*v.y-vv*u.y)/det,y:a.y + (vv*u.x-uu*v.x)/det)
            let r = hypot(a.x-c.x,a.y-c.y)
            guard (10...130).contains(r), sqrt(vv) > 1.16*r else { return nil }
            var previous = atan2(a.y-c.y,a.x-c.x)
            var total = 0.0, travel = 0.0
            for s in samples {
                let x = s.x-c.x, y = s.y-c.y
                guard abs(hypot(x,y)-r) < r*0.14 else { return nil }
                let angle = atan2(y,x)
                let step = atan2(sin(angle-previous),cos(angle-previous))
                guard abs(step) < 0.7 else { return nil }
                total += step
                travel += abs(step)
                previous = angle
            }
            guard abs(total) >= 1.25, abs(total) >= travel*0.92 else { return nil }
            center = c
            radius = r
        }
        guard let center else { return nil }
        let x = point.x-center.x, y = point.y-center.y
        let distance = hypot(x,y)
        if distance < radius*0.36 || distance > radius*2 { return Face.wheel }
        return P(x:Face.wheel.x+65*x/distance,y:Face.wheel.y+65*y/distance)
    }
}

extension NSTouch {
    var wheelPoint: P {
        P(x:normalizedPosition.x * deviceSize.width,y:(1-normalizedPosition.y) * deviceSize.height)
    }
}
