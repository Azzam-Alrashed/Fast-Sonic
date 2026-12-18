import SwiftUI
import SceneKit

@main
struct SuperFastSpikyApp: App {
    var body: some Scene {
        WindowGroup { ContentView().statusBarHidden() }
    }
}

struct ContentView: View {
    @StateObject private var game = Game()

    var body: some View {
        ZStack {
            GameSceneView(game: game).ignoresSafeArea()

            VStack {
                HStack {
                    Text(String(repeating: "❤️", count: game.hearts) + String(repeating: "🤍", count: 3 - game.hearts))
                        .font(.system(size: 44))
                    Spacer()
                    Text("⭐ \(game.score)")
                        .font(.system(size: 44, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white).shadow(radius: 3)
                }
                .padding(.horizontal, 30).padding(.top, 20)
                Spacer()
                HStack(alignment: .bottom) {
                    PadButton(symbol: "arrow.left") { game.left() }
                    Spacer()
                    PadButton(symbol: "arrow.up") { game.jump() }.padding(.bottom, 60)
                    Spacer()
                    PadButton(symbol: "arrow.right") { game.right() }
                }
                .padding(.horizontal, 40).padding(.bottom, 40)
            }
            .opacity(game.isOver ? 0 : 1)

            if game.isOver { GameOverView(game: game) }
        }
    }
}

/// Fires the moment a finger touches it, so the game feels quick.
struct PadButton: View {
    let symbol: String
    let action: () -> Void
    @State private var pressed = false

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: 64, weight: .heavy))
            .foregroundStyle(.black)
            .frame(width: 150, height: 150)
            .background(.white.opacity(0.9), in: RoundedRectangle(cornerRadius: 30))
            .overlay(RoundedRectangle(cornerRadius: 30).stroke(.black, lineWidth: 6))
            .scaleEffect(pressed ? 0.88 : 1)
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { _ in if !pressed { pressed = true; action() } }
                .onEnded { _ in pressed = false })
    }
}

struct GameOverView: View {
    @ObservedObject var game: Game

    var body: some View {
        ZStack {
            Color.black.opacity(0.55).ignoresSafeArea()
            VStack(spacing: 18) {
                Text("Game Over").font(.system(size: 56, weight: .heavy, design: .rounded))
                Text("⭐ \(game.score)").font(.system(size: 44, weight: .bold, design: .rounded))
                Text("🏆 Leaderboard").font(.system(size: 32, weight: .bold, design: .rounded)).padding(.top, 10)
                VStack(spacing: 8) {
                    ForEach(Array(game.leaderboard.enumerated()), id: \.offset) { i, s in
                        HStack {
                            Text(["🥇", "🥈", "🥉", "4.", "5."][i]).frame(width: 50)
                            Spacer()
                            Text("\(s)").fontWeight(s == game.score ? .heavy : .regular)
                        }
                        .font(.system(size: 30, design: .rounded))
                        .padding(.horizontal, 24).padding(.vertical, 6)
                        .background(s == game.score ? Color.yellow.opacity(0.5) : Color.clear, in: Capsule())
                    }
                }
                .frame(width: 320)
                Button { game.restart() } label: {
                    Label("Play again", systemImage: "arrow.counterclockwise")
                        .font(.system(size: 34, weight: .heavy, design: .rounded))
                        .padding(.horizontal, 40).padding(.vertical, 18)
                        .background(.blue, in: Capsule()).foregroundStyle(.white)
                }
                .padding(.top, 10)
            }
            .padding(40)
            .background(.white, in: RoundedRectangle(cornerRadius: 36))
        }
    }
}

struct GameSceneView: UIViewRepresentable {
    let game: Game
    func makeUIView(context: Context) -> SCNView {
        let v = SCNView()
        v.scene = game.scene
        v.pointOfView = game.cameraNode
        v.delegate = game
        v.isPlaying = true
        v.rendersContinuously = true
        return v
    }
    func updateUIView(_ uiView: SCNView, context: Context) {}
}
