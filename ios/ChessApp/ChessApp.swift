import GoogleSignIn
import SwiftUI

@main
struct ChessApp: App {
    @StateObject private var settings: AppSettings
    @StateObject private var history: HistoryStore
    @StateObject private var model: GameModel
    @StateObject private var router = Router()

    init() {
        Theme.applyAppearance()
        let s = AppSettings()
        let h = HistoryStore()
        _settings = StateObject(wrappedValue: s)
        _history = StateObject(wrappedValue: h)
        _model = StateObject(wrappedValue: GameModel(settings: s, history: h))
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(settings)
                .environmentObject(history)
                .environmentObject(model)
                .environmentObject(router)
                .onOpenURL { GIDSignIn.sharedInstance.handle($0) }
        }
    }
}
