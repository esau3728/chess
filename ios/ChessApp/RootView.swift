import SwiftUI

#if DEBUG
// The knight's turn that shows it in profile, facing left (checked with -renderLogos knights).
private let knightProfile: Float = 0
#endif

struct RootView: View {
    @EnvironmentObject var model: GameModel
    @EnvironmentObject var router: Router
    @EnvironmentObject var settings: AppSettings
    @EnvironmentObject var history: HistoryStore
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        ZStack {
            TabView(selection: $router.tab) {
                NavigationStack(path: $router.playPath) {
                    PlayHomeView()
                        .navigationDestination(for: PlayRoute.self) { route in
                            switch route {
                            case .computer: ComputerSetupView()
                            case .online: OnlineSetupView()
                            case .friend: FriendSetupView()
                            }
                        }
                }
                .tabItem { Label(AppTab.play.title, systemImage: AppTab.play.icon) }
                .tag(AppTab.play)

                NavigationStack { HistoryView() }
                    .tabItem { Label(AppTab.games.title, systemImage: AppTab.games.icon) }
                    .tag(AppTab.games)

                NavigationStack { SettingsView() }
                    .tabItem { Label(AppTab.settings.title, systemImage: AppTab.settings.icon) }
                    .tag(AppTab.settings)
            }
            .tint(Theme.primarySoft)

            ToastView(text: model.showGame ? nil : model.toast)
        }
        .preferredColorScheme(.dark)
        .fullScreenCover(isPresented: $model.showGame) {
            GameScreen()
                .environmentObject(model)
                .environmentObject(settings)
                .environmentObject(router)
                .environmentObject(history)
        }
        .sheet(item: $router.review) { record in
            GameReviewView(record: record)
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background { model.appLeft() }
            if phase == .active { model.appBecameActive() }
        }
        .onAppear(perform: devLaunchOptions)
        .task {
            PieceSprites.renderAll()
            model.refreshProfile()
            #if DEBUG
            if let which = UserDefaults.standard.string(forKey: "renderLogos") {
                LogoLab.run(drafts: which == "knights"
                    ? [0, Float.pi / 2, Float.pi, -Float.pi / 2, Float.pi / 4, -Float.pi / 4].map { .init(name: "Knight", piece: "N", yaw: $0) }
                    : [.init(name: "King", piece: "K", yaw: 0), .init(name: "Queen", piece: "Q", yaw: 0),
                       .init(name: "Rook", piece: "R", yaw: 0), .init(name: "Bishop", piece: "B", yaw: 0),
                       .init(name: "Knight", piece: "N", yaw: knightProfile),
                       .init(name: "Knight", piece: "N", yaw: knightProfile, mirrored: true),
                       .init(name: "Pawn", piece: "P", yaw: 0)])
            }
            #endif
        }
    }

    /// Launch arguments used for screenshots and testing on the simulator.
    private func devLaunchOptions() {
        let d = UserDefaults.standard
        if let t = d.string(forKey: "tab"), let tab = AppTab(rawValue: t) { router.tab = tab }
        if let r = d.string(forKey: "route") {
            router.playPath = [r == "online" ? .online : r == "friend" ? .friend : .computer]
        }
        if let c = d.string(forKey: "autoComputer") {
            model.playComputer(level: d.string(forKey: "autoLevel") ?? "medium", color: c,
                                 minutes: d.integer(forKey: "autoMinutes") > 0 ? d.integer(forKey: "autoMinutes") : 10)
        }
    }
}
