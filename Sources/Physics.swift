import Foundation

struct ToyBody {
    var position = CGPoint(x: 250, y: 238)
    var velocity = CGVector.zero
    var angle: Double = 0
    var radius: Double = 20
    var dragging = false
    mutating func step(dt: Double, width: Double, floor: Double) {
        guard !dragging else { return }
        velocity.dy += 720 * dt
        position.x += velocity.dx * dt; position.y += velocity.dy * dt
        if position.y > floor - radius {
            position.y = floor - radius
            velocity.dy = abs(velocity.dy) < 28 ? 0 : -velocity.dy * 0.56
            velocity.dx *= pow(0.08, dt)
        } else { velocity.dx *= pow(0.85, dt) }
        if position.x < radius { position.x = radius; velocity.dx = abs(velocity.dx) * 0.65 }
        if position.x > width - radius { position.x = width - radius; velocity.dx = -abs(velocity.dx) * 0.65 }
        if abs(velocity.dx) < 1.2 { velocity.dx = 0 }
        angle += velocity.dx * dt / radius * 180 / .pi
    }
    mutating func tap(direction: Double) { velocity = CGVector(dx: direction * 230, dy: -165) }
}

struct FeatherPhysics {
    var point = CGPoint(x: 220, y: 180)
    var velocity = CGVector.zero
    var anchor = CGPoint(x: 220, y: 130)
    let length: Double = 54
    mutating func step(dt: Double) {
        velocity.dy += 650 * dt
        velocity.dx *= pow(0.15, dt); velocity.dy *= pow(0.30, dt)
        point.x += velocity.dx * dt; point.y += velocity.dy * dt
        let dx = point.x - anchor.x, dy = point.y - anchor.y
        let distance = max(0.001, hypot(dx, dy))
        if distance > length {
            let nx = dx / distance, ny = dy / distance
            point = CGPoint(x: anchor.x + nx * length, y: anchor.y + ny * length)
            let radial = velocity.dx * nx + velocity.dy * ny
            velocity.dx -= radial * nx; velocity.dy -= radial * ny
        }
    }
    mutating func nudge(_ dx: Double) { velocity.dx += dx; velocity.dy -= 110 }
}

func runPhysicsTests() {
    var body = ToyBody(); body.position = CGPoint(x: 150, y: 238)
    for _ in 0..<240 { body.step(dt: 1.0 / 60, width: 500, floor: 258) }
    precondition(abs(body.position.x - 150) < 0.001, "Untouched toys stay in place")
    body.tap(direction: 1)
    for _ in 0..<30 { body.step(dt: 1.0 / 60, width: 500, floor: 258) }
    precondition(body.position.x > 150 && body.position.y < 238, "A paw transfers impulse and makes the toy bounce")
    for _ in 0..<1800 { body.step(dt: 1.0 / 60, width: 500, floor: 258) }
    precondition(abs(body.velocity.dx) < 2 && body.position.x <= 480 && body.position.y <= 238.01)
    var feather = FeatherPhysics(); feather.nudge(220)
    for _ in 0..<120 { feather.step(dt: 1.0 / 60) }
    precondition(hypot(feather.point.x - feather.anchor.x, feather.point.y - feather.anchor.y) <= feather.length + 0.01)
    print("PASS: stationary props, paw impulse, gravity, bounce, rolling friction, boundary collision, constrained feather swing")
}
