import Foundation
import GoogleSignIn
import SwiftUI

/// One game as the server describes it. The phone never decides anything:
/// legal moves, clocks and results all come from the server.
struct GameState: Equatable {
    let gameId: String
    let mode: String // "bot" | "quick" | "friend"
    let minutes: Int
    let level: String?
    let you: String
    let opponent: String // "bot" | "player"
    let yourName: String
    let opponentName: String
    let opponentOnline: Bool
    let fen: String
    let turn: String
    let wMs: Double
    let bMs: Double
    let moves: [String: [String]]
    let lastFrom: String?
    let lastTo: String?
    let history: [String]
    let check: Bool
    let over: Bool
    let result: String?
    let reason: String?
    let drawOffer: String? // "you" | "opponent"
    let rematchYou: Bool
    let rematchOpponent: Bool
    let yourRating: Int?
    let yourProvisional: Bool
    let opponentRating: Int?
    let opponentProvisional: Bool
    let ratingChange: Int? // your change, once a rated game is over

    init?(_ o: [String: Any]) {
        guard let you = o["you"] as? String,
              let fen = o["fen"] as? String,
              let turn = o["turn"] as? String,
              let clocks = o["clocks"] as? [String: Any],
              let w = (clocks["w"] as? NSNumber)?.doubleValue,
              let b = (clocks["b"] as? NSNumber)?.doubleValue,
              let over = o["over"] as? Bool
        else { return nil }
        gameId = o["gameId"] as? String ?? ""
        mode = o["mode"] as? String ?? "quick"
        minutes = (o["minutes"] as? NSNumber)?.intValue ?? 5
        level = o["level"] as? String
        self.you = you
        opponent = o["opponent"] as? String ?? "player"
        yourName = o["yourName"] as? String ?? "You"
        opponentName = o["opponentName"] as? String ?? "Opponent"
        opponentOnline = o["opponentOnline"] as? Bool ?? true
        self.fen = fen
        self.turn = turn
        wMs = w
        bMs = b
        moves = (o["moves"] as? [String: [String]]) ?? [:]
        let last = o["lastMove"] as? [String: Any]
        lastFrom = last?["from"] as? String
        lastTo = last?["to"] as? String
        history = o["history"] as? [String] ?? []
        check = o["check"] as? Bool ?? false
        self.over = over
        result = o["result"] as? String
        reason = o["reason"] as? String
        drawOffer = o["drawOffer"] as? String
        let rm = o["rematch"] as? [String: Any]
        rematchYou = rm?["you"] as? Bool ?? false
        rematchOpponent = rm?["opponent"] as? Bool ?? false
        let yr = o["yourRating"] as? [String: Any]
        yourRating = (yr?["rating"] as? NSNumber)?.intValue
        yourProvisional = yr?["provisional"] as? Bool ?? false
        let orr = o["opponentRating"] as? [String: Any]
        opponentRating = (orr?["rating"] as? NSNumber)?.intValue
        opponentProvisional = orr?["provisional"] as? Bool ?? false
        ratingChange = ((o["ratingChange"] as? [String: Any])?["you"] as? NSNumber)?.intValue
    }

    var yourRatingText: String? { ratingText(yourRating, yourProvisional) }
    var opponentRatingText: String? { ratingText(opponentRating, opponentProvisional) }

    var myTurn: Bool { !over && turn == you }
    var opponentColor: String { you == "w" ? "b" : "w" }
    func clock(_ c: String) -> Double { c == "w" ? wMs : bMs }
    /// A clock is low once it is under 10% of its starting time.
    var lowTimeMs: Double { Double(minutes) * 60_000 * 0.1 }

    var outcome: Outcome? {
        guard over, let result else { return nil }
        if result == "1/2-1/2" { return .draw }
        let whiteWon = result == "1-0"
        return (whiteWon == (you == "w")) ? .win : .loss
    }

    var modeTitle: String {
        switch mode {
        case "bot": "Computer · \((level ?? "medium").capitalized)"
        case "friend": "Friend game"
        default: "Quick game"
        }
    }
}

/// "1500?" while a rating is still provisional, "1500" once it has settled.
func ratingText(_ rating: Int?, _ provisional: Bool) -> String? {
    rating.map { "\($0)\(provisional ? "?" : "")" }
}

struct Profile: Codable, Equatable {
    let rating: Int
    let provisional: Bool
    let games: Int
}

enum Phase: Equatable {
    case idle
    case connecting(String) // what we are waiting for
    case searching(minutes: Int, since: Date)
    case friendCode(code: String, minutes: Int)
    case playing
}

/// WebSocket link to the game server and the state of the current game.
@MainActor
final class GameModel: ObservableObject {
    @Published private(set) var phase: Phase = .idle
    @Published private(set) var state: GameState?
    @Published private(set) var stateAt = Date()
    @Published private(set) var stateVersion = 0
    @Published private(set) var connected = false
    @Published var showGame = false
    @Published var toast: String?
    /// Your practice rating, as the server last reported it (kept between launches).
    @Published private(set) var profile: Profile?
    /// The Google account you're signed in with, if any.
    @Published private(set) var account: AccountInfo?
    @Published private(set) var signingIn = false

    private let settings: AppSettings
    private let history: HistoryStore
    private var task: URLSessionWebSocketTask?
    private var pending: [[String: Any]] = []
    private var token: String?
    private var resumeToken: String?
    private var reconnectAttempts = 0
    private var connectWatch: Task<Void, Never>?
    private var toastTask: Task<Void, Never>?
    private var lastSetup: [String: Any]?
    private var lowTimeTask: Task<Void, Never>?
    private var lowTimeWarned: String? // game id already warned
    /// Dev/testing only: moves played automatically when it is our turn (launch argument -autoMoves).
    private var autoMoves: [String] = []

    init(settings: AppSettings, history: HistoryStore) {
        self.settings = settings
        self.history = history
        if let s = UserDefaults.standard.string(forKey: "autoMoves") {
            autoMoves = s.split(separator: ",").map(String.init)
        }
        if let data = UserDefaults.standard.data(forKey: "profile.v1") {
            profile = try? JSONDecoder().decode(Profile.self, from: data)
        }
        if Keychain.get("session") != nil, let data = UserDefaults.standard.data(forKey: "account.v1") {
            account = try? JSONDecoder().decode(AccountInfo.self, from: data)
        }
    }

    // MARK: Google sign-in

    func signInWithGoogle() {
        guard GoogleAuth.isConfigured else {
            showToast("Google sign-in isn't set up yet.")
            return
        }
        guard !signingIn else { return }
        signingIn = true
        Task {
            do {
                let token = try await GoogleAuth.idToken()
                // The server checks the token with Google and replies "signed_in".
                send(["type": "sign_in", "provider": "google", "idToken": token])
            } catch {
                signingIn = false
                if !GoogleAuth.isCancel(error) { showToast("Google sign-in didn't work. Try again.") }
            }
        }
    }

    func signOut() {
        send(["type": "sign_out", "session": Keychain.get("session") ?? ""])
        Keychain.set("session", nil)
        GIDSignIn.sharedInstance.signOut()
        setAccount(nil)
    }

    private func setAccount(_ a: AccountInfo?) {
        account = a
        if let a, let data = try? JSONEncoder().encode(a) {
            UserDefaults.standard.set(data, forKey: "account.v1")
        } else {
            UserDefaults.standard.removeObject(forKey: "account.v1")
        }
    }

    /// Ask the server for your current rating.
    func refreshProfile() {
        if connected, let t = task { write(t, identifyMessage) } else { connect() }
    }

    private var identifyMessage: [String: Any] {
        var m: [String: Any] = ["type": "identify", "key": settings.playerKey, "name": settings.name]
        if let session = Keychain.get("session") { m["session"] = session }
        return m
    }

    var inGame: Bool { phase == .playing && state.map { !$0.over } == true }

    // MARK: Starting games (all free: no entry fee, no prize)

    func playComputer(level: String, color: String, minutes: Int) {
        let msg: [String: Any] = ["type": "find", "mode": "bot", "level": level, "color": color, "minutes": minutes, "name": settings.name]
        lastSetup = msg
        startWaiting("Setting up the board…")
        send(msg)
    }

    func findQuick(minutes: Int) {
        let msg: [String: Any] = ["type": "find", "mode": "quick", "minutes": minutes, "name": settings.name]
        lastSetup = msg
        startWaiting("Connecting…")
        send(msg)
    }

    func createFriendGame(minutes: Int) {
        lastSetup = nil
        startWaiting("Creating a game code…")
        send(["type": "friend_create", "minutes": minutes, "name": settings.name])
    }

    func joinFriendGame(code: String) {
        lastSetup = nil
        phase = .connecting("Joining…")
        send(["type": "friend_join", "code": code, "name": settings.name])
    }

    /// Same kind of game again (a new game, not a rematch).
    func playAgain() {
        guard var msg = lastSetup else { return close() }
        msg["name"] = settings.name
        startWaiting("Setting up the board…")
        send(msg)
    }

    var canPlayAgain: Bool { lastSetup != nil }

    private func startWaiting(_ what: String) {
        state = nil
        phase = .connecting(what)
        showGame = true
    }

    func cancel() {
        if connected { send(["type": "cancel"]) }
        pending.removeAll()
        phase = .idle
        showGame = false
    }

    /// Leave the game screen. A game still in progress is resigned.
    func close() {
        if inGame { send(["type": "resign"]) }
        if case .searching = phase { send(["type": "cancel"]) }
        if case .friendCode = phase { send(["type": "cancel"]) }
        phase = .idle
        state = nil
        showGame = false
    }

    // MARK: In-game actions

    func move(_ from: String, _ to: String, promotion: String? = nil) {
        var m: [String: Any] = ["type": "move", "from": from, "to": to]
        if let promotion { m["promotion"] = promotion }
        send(m)
    }

    func resign() { send(["type": "resign"]) }
    func offerDraw() { send(["type": "offer_draw"]) }
    func acceptDraw() { send(["type": "accept_draw"]) }
    func declineDraw() { send(["type": "decline_draw"]) }
    func rematch() { send(["type": "rematch"]) }
    func appLeft() { if inGame { send(["type": "app_left"]) } }

    func appBecameActive() {
        if inGame && !connected {
            resumeToken = token
            connect()
        }
    }

    func showToast(_ text: String) {
        toast = text
        toastTask?.cancel()
        toastTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(2.6))
            guard !Task.isCancelled else { return }
            self?.toast = nil
        }
    }

    // MARK: Connection

    private func send(_ o: [String: Any]) {
        if connected, let t = task {
            write(t, o)
        } else {
            pending.append(o)
            connect()
        }
    }

    private func write(_ t: URLSessionWebSocketTask, _ o: [String: Any]) {
        guard let data = try? JSONSerialization.data(withJSONObject: o),
              let text = String(data: data, encoding: .utf8) else { return }
        t.send(.string(text)) { _ in }
    }

    private func connect() {
        guard task == nil else { return }
        guard let url = URL(string: settings.serverURL.trimmingCharacters(in: .whitespaces)),
              url.scheme == "ws" || url.scheme == "wss" else {
            fail("The server address in Settings isn't valid.")
            return
        }
        let t = URLSession.shared.webSocketTask(with: url)
        task = t
        t.resume()
        receive(t)
        connectWatch?.cancel()
        connectWatch = Task { [weak self] in
            try? await Task.sleep(for: .seconds(6))
            guard let self, !Task.isCancelled, !self.connected, self.task === t else { return }
            t.cancel(with: .goingAway, reason: nil)
            self.task = nil
            self.lost()
        }
    }

    private func receive(_ t: URLSessionWebSocketTask) {
        t.receive { [weak self] result in
            Task { @MainActor in
                guard let self, self.task === t else { return }
                switch result {
                case .success(let msg):
                    if case .string(let s) = msg { self.handle(s) }
                    self.receive(t)
                case .failure:
                    self.task = nil
                    self.lost()
                }
            }
        }
    }

    private func fail(_ message: String) {
        pending.removeAll()
        phase = .idle
        showGame = false
        showToast(message)
    }

    private func lost() {
        let wasConnected = connected
        connected = false
        connectWatch?.cancel()
        if inGame {
            // The clock keeps running on the server. Try to take the seat back.
            resumeToken = resumeToken ?? token
            if reconnectAttempts < 8 {
                reconnectAttempts += 1
                if reconnectAttempts == 1 { showToast("Connection lost. Reconnecting…") }
                Task { [weak self] in
                    try? await Task.sleep(for: .seconds(1.5))
                    self?.connect()
                }
            } else {
                showToast("Can't reach the game server. Your clock is still running.")
            }
            return
        }
        switch phase {
        case .connecting, .searching, .friendCode:
            fail(wasConnected ? "Lost the connection to the game server." : "Can't reach the game server. Check the address in Settings.")
        default:
            pending.removeAll()
        }
    }

    private func handle(_ text: String) {
        guard let data = text.data(using: .utf8),
              let o = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let type = o["type"] as? String else { return }
        switch type {
        case "hello":
            connected = true
            reconnectAttempts = 0
            connectWatch?.cancel()
            token = o["token"] as? String
            guard let t = task else { return }
            if let old = resumeToken {
                resumeToken = nil
                write(t, ["type": "resume", "token": old])
            }
            write(t, identifyMessage)
            let queued = pending
            pending.removeAll()
            for m in queued { write(t, m) }
        case "resumed":
            if o["game"] as? Bool == true {
                token = o["token"] as? String ?? token
                showToast("Reconnected.")
            }
        case "queued":
            let minutes = (o["minutes"] as? NSNumber)?.intValue ?? settings.minutes
            phase = .searching(minutes: minutes, since: Date())
        case "friend_code":
            if let code = o["code"] as? String {
                phase = .friendCode(code: code, minutes: (o["minutes"] as? NSNumber)?.intValue ?? 10)
            }
        case "cancelled":
            break
        case "profile":
            guard let r = (o["rating"] as? NSNumber)?.intValue else { return }
            let p = Profile(rating: r, provisional: o["provisional"] as? Bool ?? true,
                            games: (o["games"] as? NSNumber)?.intValue ?? 0)
            profile = p
            if let data = try? JSONEncoder().encode(p) {
                UserDefaults.standard.set(data, forKey: "profile.v1")
            }
            if o["sessionExpired"] as? Bool == true {
                Keychain.set("session", nil)
                setAccount(nil)
                showToast("You were signed out. Sign in again to keep your rating.")
            } else if let a = o["account"] as? [String: Any] {
                setAccount(AccountInfo(name: a["name"] as? String, email: a["email"] as? String))
            } else if o["account"] is NSNull {
                setAccount(nil)
            }
        case "signed_in":
            signingIn = false
            if let session = o["session"] as? String { Keychain.set("session", session) }
            let name = o["name"] as? String
            setAccount(AccountInfo(name: name, email: o["email"] as? String))
            // Use the Google first name until the player picks their own.
            if settings.name == "Player", let first = name?.split(separator: " ").first {
                settings.name = String(first.prefix(20))
            }
            showToast("Signed in\(name.map { " as \($0)" } ?? "").")
        case "state":
            guard let s = GameState(o) else { return }
            let previous = state
            state = s
            playSounds(s, previous: previous)
            scheduleLowTimeWarning(s)
            stateAt = Date()
            stateVersion += 1
            phase = .playing
            showGame = true
            if s.over { record(s) }
            if s.myTurn, !autoMoves.isEmpty {
                let m = autoMoves.removeFirst()
                if m.count >= 4 {
                    let from = String(m.prefix(2))
                    let to = String(m.dropFirst(2).prefix(2))
                    Task { [weak self] in
                        try? await Task.sleep(for: .milliseconds(400))
                        self?.move(from, to)
                    }
                }
            }
        case "info":
            if let m = o["message"] as? String { showToast(m) }
        case "error":
            let m = (o["message"] as? String) ?? "Something went wrong."
            let code = o["code"] as? String
            if code == "no_code" || code == "own_code" {
                phase = .idle
                showGame = false
            }
            if code == "move_rejected" && m == "That move isn't legal." { return } // the board just snaps back
            if code == "sign_in_failed" || code == "bad_sign_in" || (code == "in_game" && signingIn) {
                signingIn = false
                GIDSignIn.sharedInstance.signOut()
            }
            showToast(m)
        default:
            break
        }
    }

    // MARK: Sounds

    private func sound(_ e: Sounds.Effect, after seconds: Double = 0) {
        if settings.sounds { Sounds.shared.play(e, after: seconds) }
    }

    private func playSounds(_ s: GameState, previous prev: GameState?) {
        guard let prev, prev.gameId == s.gameId else {
            if !s.over && s.history.isEmpty { sound(.start) }
            return
        }
        if s.history.count > prev.history.count, let san = s.history.last, !san.contains("#") {
            if san.contains("+") { sound(.check) }
            else if san.contains("x") { sound(.capture) }
            else if san.hasPrefix("O-O") { sound(.castle) }
            else { sound(.move) }
        }
        guard s.over, !prev.over, let outcome = s.outcome else { return }
        let ending: Sounds.Effect = outcome == .win ? .win : outcome == .loss ? .loss : .draw
        switch s.reason {
        case "checkmate":
            sound(.checkmate)
            sound(ending, after: 0.8)
        case "timeout":
            sound(.timeout)
            sound(ending, after: 0.6)
        default:
            sound(ending)
        }
    }

    /// One warning per game when your own clock drops under 10% of its starting time.
    private func scheduleLowTimeWarning(_ s: GameState) {
        lowTimeTask?.cancel()
        guard !s.over, s.turn == s.you, lowTimeWarned != s.gameId else { return }
        let wait = max(0, s.clock(s.you) - s.lowTimeMs) / 1000
        let id = s.gameId
        lowTimeTask = Task { [weak self] in
            if wait > 0 { try? await Task.sleep(for: .seconds(wait)) }
            guard let self, !Task.isCancelled, let now = self.state, now.gameId == id, now.myTurn,
                  self.lowTimeWarned != id else { return }
            self.lowTimeWarned = id
            self.sound(.lowtime)
            self.showToast("Under 10% of your time left")
        }
    }

    private func record(_ s: GameState) {
        guard !s.gameId.isEmpty, let outcome = s.outcome else { return }
        history.add(GameRecord(
            id: s.gameId, date: Date(), mode: s.mode, level: s.level, minutes: s.minutes,
            opponentName: s.opponentName, you: s.you, result: s.result ?? "",
            reason: s.reason ?? "", outcome: outcome, moves: s.history, ratingChange: s.ratingChange))
    }
}

extension String {
    /// "checkmate" → "by checkmate", for result screens.
    var reasonText: String {
        switch self {
        case "checkmate": "by checkmate"
        case "resignation": "by resignation"
        case "timeout": "on time"
        case "agreement": "by agreement"
        case "stalemate": "by stalemate"
        case "insufficient material": "by insufficient material"
        case "repetition": "by repetition"
        case "fifty-move rule": "by the fifty-move rule"
        default: self
        }
    }
}
