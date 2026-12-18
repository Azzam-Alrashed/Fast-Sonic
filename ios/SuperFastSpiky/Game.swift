import SceneKit
import SwiftUI

final class Game: NSObject, ObservableObject, SCNSceneRendererDelegate {
    @Published var hearts = 3
    @Published var score = 0
    @Published var isOver = false
    @Published var leaderboard: [Int] = []

    let scene = SCNScene()
    let cameraNode = SCNNode()

    private let lanesX: [Float] = [-2, 0, 2]
    private var lane = 1
    private var heroX: Float = 0, heroY: Float = 0, vy: Float = 0
    private var wantJump = false, wantReset = false
    private var speed: Float = 12, spawnIn: Float = 1, safe: Float = 0, runT: Float = 0
    private var lastTime: TimeInterval = 0
    private var over = false
    private var points = 0, lives = 3

    private let hero = SCNNode()
    private var legs: [SCNNode] = [], arms: [SCNNode] = []
    private var dashes: [SCNNode] = []
    private var things: [(node: SCNNode, lane: Int, isBox: Bool)] = []

    override init() {
        super.init()
        leaderboard = UserDefaults.standard.array(forKey: "scores") as? [Int] ?? []
        buildWorld()
        buildHero()
    }

    // MARK: Input (main thread) — the render loop picks these up
    func left() { lane = max(0, lane - 1) }
    func right() { lane = min(2, lane + 1) }
    func jump() { wantJump = true }
    func restart() { wantReset = true }

    // MARK: World
    private func mat(_ c: UIColor) -> SCNMaterial {
        let m = SCNMaterial(); m.diffuse.contents = c; m.lightingModel = .blinn
        return m
    }

    private func buildWorld() {
        let sky = UIColor(red: 0.55, green: 0.8, blue: 1, alpha: 1)
        scene.background.contents = sky
        scene.fogColor = sky; scene.fogStartDistance = 40; scene.fogEndDistance = 75

        let grass = SCNNode(geometry: SCNBox(width: 200, height: 0.1, length: 200, chamferRadius: 0))
        grass.geometry?.materials = [mat(UIColor(red: 0.45, green: 0.78, blue: 0.35, alpha: 1))]
        grass.position = SCNVector3(0, -0.1, -60)
        scene.rootNode.addChildNode(grass)

        let road = SCNNode(geometry: SCNBox(width: 6.4, height: 0.1, length: 200, chamferRadius: 0))
        road.geometry?.materials = [mat(UIColor(white: 0.93, alpha: 1))]
        road.position = SCNVector3(0, -0.04, -60)
        scene.rootNode.addChildNode(road)

        for x: Float in [-3.25, 3.25] {
            let edge = SCNNode(geometry: SCNBox(width: 0.18, height: 0.25, length: 200, chamferRadius: 0.05))
            edge.geometry?.materials = [mat(UIColor(white: 0.1, alpha: 1))]
            edge.position = SCNVector3(x, 0.05, -60)
            scene.rootNode.addChildNode(edge)
        }
        for i in 0..<20 {
            for x: Float in [-1, 1] {
                let d = SCNNode(geometry: SCNBox(width: 0.12, height: 0.02, length: 1.4, chamferRadius: 0))
                d.geometry?.materials = [mat(UIColor(white: 0.55, alpha: 1))]
                d.position = SCNVector3(x, 0.02, 8 - Float(i) * 4)
                scene.rootNode.addChildNode(d); dashes.append(d)
            }
        }

        let sun = SCNNode(); sun.light = SCNLight()
        sun.light?.type = .directional; sun.light?.intensity = 900
        sun.light?.castsShadow = true; sun.light?.shadowMode = .forward
        sun.light?.shadowColor = UIColor(white: 0, alpha: 0.35)
        sun.eulerAngles = SCNVector3(-1.0, 0.5, 0)
        scene.rootNode.addChildNode(sun)
        let amb = SCNNode(); amb.light = SCNLight(); amb.light?.type = .ambient; amb.light?.intensity = 450
        scene.rootNode.addChildNode(amb)

        cameraNode.camera = SCNCamera(); cameraNode.camera?.fieldOfView = 60
        cameraNode.position = SCNVector3(0, 5.5, 10)
        cameraNode.look(at: SCNVector3(0, 1.2, -6))
        scene.rootNode.addChildNode(cameraNode)
    }

    // Our own speedy spiky runner, seen from behind as it runs forward
    private func buildHero() {
        let blue = mat(UIColor(red: 0.12, green: 0.38, blue: 0.95, alpha: 1))
        let skin = mat(UIColor(red: 1, green: 0.86, blue: 0.72, alpha: 1))

        let body = SCNNode(geometry: SCNCapsule(capRadius: 0.38, height: 1.1))
        body.geometry?.materials = [blue]; body.position = SCNVector3(0, 1.15, 0)
        hero.addChildNode(body)
        let belly = SCNNode(geometry: SCNSphere(radius: 0.3))
        belly.geometry?.materials = [skin]; belly.position = SCNVector3(0, 1.1, -0.18)
        hero.addChildNode(belly)

        let head = SCNNode(geometry: SCNSphere(radius: 0.5))
        head.geometry?.materials = [blue]; head.position = SCNVector3(0, 2.05, 0)
        hero.addChildNode(head)
        let muzzle = SCNNode(geometry: SCNSphere(radius: 0.26))
        muzzle.geometry?.materials = [skin]; muzzle.position = SCNVector3(0, 1.92, -0.38)
        hero.addChildNode(muzzle)
        for ex: Float in [-0.17, 0.17] {
            let eye = SCNNode(geometry: SCNSphere(radius: 0.13))
            eye.geometry?.materials = [mat(.white)]; eye.position = SCNVector3(ex, 2.15, -0.42)
            hero.addChildNode(eye)
        }

        // Spikes sweep backwards (towards the camera)
        let spikes: [(Float, Float)] = [(0, 0.3), (-0.3, 0.15), (0.3, 0.15), (-0.2, -0.15), (0.2, -0.15), (0, -0.05)]
        for (dx, dy) in spikes {
            let s = SCNNode(geometry: SCNCone(topRadius: 0, bottomRadius: 0.2, height: 0.9))
            s.geometry?.materials = [blue]
            s.position = SCNVector3(dx, 2.05 + dy, 0.45)
            s.eulerAngles = SCNVector3(Float.pi / 2 - 0.35 - dy, 0, -dx * 0.8)
            hero.addChildNode(s)
        }

        for side: Float in [-1, 1] {
            let armPivot = SCNNode(); armPivot.position = SCNVector3(side * 0.48, 1.5, 0)
            let arm = SCNNode(geometry: SCNCapsule(capRadius: 0.1, height: 0.75))
            arm.geometry?.materials = [skin]; arm.position = SCNVector3(0, -0.32, 0)
            armPivot.addChildNode(arm); hero.addChildNode(armPivot); arms.append(armPivot)

            let legPivot = SCNNode(); legPivot.position = SCNVector3(side * 0.2, 0.7, 0)
            let leg = SCNNode(geometry: SCNCapsule(capRadius: 0.12, height: 0.7))
            leg.geometry?.materials = [blue]; leg.position = SCNVector3(0, -0.3, 0)
            let shoe = SCNNode(geometry: SCNBox(width: 0.3, height: 0.18, length: 0.45, chamferRadius: 0.08))
            shoe.geometry?.materials = [mat(.orange)]; shoe.position = SCNVector3(0, -0.62, -0.08)
            legPivot.addChildNode(leg); legPivot.addChildNode(shoe)
            hero.addChildNode(legPivot); legs.append(legPivot)
        }
        hero.castsShadow = true
        scene.rootNode.addChildNode(hero)
    }

    private func spawn() {
        let l = Int.random(in: 0..<3)
        let z: Float = -70
        if Int.random(in: 0..<10) < 4 {
            let box = SCNNode(geometry: SCNBox(width: 1.4, height: 1.4, length: 1.4, chamferRadius: 0.08))
            box.geometry?.materials = [mat(UIColor(red: 0.82, green: 0.6, blue: 0.35, alpha: 1))]
            for r: Float in [0.785, -0.785] {
                let bar = SCNNode(geometry: SCNBox(width: 1.5, height: 0.16, length: 0.04, chamferRadius: 0.02))
                bar.geometry?.materials = [mat(.black)]
                bar.position = SCNVector3(0, 0, 0.71); bar.eulerAngles.z = r
                box.addChildNode(bar)
            }
            box.position = SCNVector3(lanesX[l], 0.7, z)
            scene.rootNode.addChildNode(box); things.append((box, l, true))
        } else {
            let gold = mat(UIColor(red: 1, green: 0.82, blue: 0.1, alpha: 1))
            gold.specular.contents = UIColor.white
            for k in 0..<3 {
                let coin = SCNNode(geometry: SCNCylinder(radius: 0.38, height: 0.1))
                coin.geometry?.materials = [gold]
                coin.eulerAngles.x = .pi / 2
                let holder = SCNNode(); holder.addChildNode(coin)
                holder.position = SCNVector3(lanesX[l], 0.9, z - Float(k) * 2)
                holder.runAction(.repeatForever(.rotateBy(x: 0, y: .pi * 2, z: 0, duration: 1.2)))
                scene.rootNode.addChildNode(holder); things.append((holder, l, false))
            }
        }
    }

    private func doReset() {
        things.forEach { $0.node.removeFromParentNode() }
        things = []
        lane = 1; heroX = 0; heroY = 0; vy = 0; speed = 12; spawnIn = 1; safe = 0
        points = 0; lives = 3; over = false
        DispatchQueue.main.async { self.hearts = 3; self.score = 0; self.isOver = false }
    }

    private func gameOver() {
        over = true
        var list = UserDefaults.standard.array(forKey: "scores") as? [Int] ?? []
        list.append(points)
        list = Array(list.sorted(by: >).prefix(5))
        UserDefaults.standard.set(list, forKey: "scores")
        DispatchQueue.main.async { self.leaderboard = list; self.isOver = true }
    }

    // MARK: Game loop (render thread)
    func renderer(_ renderer: SCNSceneRenderer, updateAtTime time: TimeInterval) {
        let dt = Float(lastTime == 0 ? 0 : min(time - lastTime, 0.05))
        lastTime = time
        if wantReset { wantReset = false; doReset() }
        if over { wantJump = false; return }

        runT += dt
        speed = min(28, 12 + Float(points) / 40)

        spawnIn -= dt
        if spawnIn <= 0 { spawn(); spawnIn = Float.random(in: 0.7...1.3) * 12 / speed * 1.2 }

        for d in dashes {
            d.position.z += speed * dt
            if d.position.z > 10 { d.position.z -= 80 }
        }

        heroX += (lanesX[lane] - heroX) * min(1, dt * 14)
        if wantJump && heroY == 0 { vy = 10 }
        wantJump = false
        vy -= 28 * dt; heroY += vy * dt
        if heroY < 0 { heroY = 0; vy = 0 }
        safe = max(0, safe - dt)

        hero.position = SCNVector3(heroX, heroY, 0)
        hero.eulerAngles.z = (heroX - lanesX[lane]) * 0.15
        hero.opacity = (safe > 0 && Int(safe * 10) % 2 == 0) ? 0.3 : 1
        let swing = heroY > 0 ? 0.6 : sin(runT * 14) * 0.9
        legs[0].eulerAngles.x = swing; legs[1].eulerAngles.x = -swing
        arms[0].eulerAngles.x = -swing; arms[1].eulerAngles.x = swing

        var newPoints = points, newLives = lives
        things = things.filter { th in
            th.node.position.z += speed * dt
            let z = th.node.position.z
            let near = th.lane == lane && abs(z) < 0.8
            if near && !th.isBox {
                newPoints += 10
                th.node.removeFromParentNode()
                return false
            }
            if near && th.isBox && heroY < 1.3 && safe == 0 {
                newLives -= 1; safe = 1.2
            }
            if z > 9 { th.node.removeFromParentNode(); return false }
            return true
        }
        if newPoints != points || newLives != lives {
            points = newPoints; lives = max(0, newLives)
            let p = points, l = lives
            DispatchQueue.main.async { self.score = p; self.hearts = l }
            if lives == 0 { gameOver() }
        }
    }
}
