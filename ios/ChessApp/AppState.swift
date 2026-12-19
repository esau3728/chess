import SwiftUI

/// User preferences, kept in UserDefaults.
@MainActor
final class AppSettings: ObservableObject {
    private let d = UserDefaults.standard

    @Published var name: String { didSet { d.set(name, forKey: "name") } }
    @Published var theme: BoardTheme { didSet { d.set(theme.rawValue, forKey: "theme") } }
    @Published var showLegal: Bool { didSet { d.set(showLegal, forKey: "showLegal") } }
    @Published var showCoords: Bool { didSet { d.set(showCoords, forKey: "showCoords") } }
    @Published var haptics: Bool { didSet { d.set(haptics, forKey: "haptics") } }
    @Published var sounds: Bool { didSet { d.set(sounds, forKey: "sounds") } }
    @Published var serverURL: String { didSet { d.set(serverURL, forKey: "serverURL") } }
    @Published var level: String { didSet { d.set(level, forKey: "level") } }
    @Published var color: String { didSet { d.set(color, forKey: "color") } }
    @Published var minutes: Int { didSet { d.set(minutes, forKey: "minutes") } }
    /// This phone's private player key. The server keeps the practice rating under it.
    let playerKey: String

    init() {
        if let k = d.string(forKey: "playerKey") {
            playerKey = k
        } else {
            playerKey = UUID().uuidString
            d.set(playerKey, forKey: "playerKey")
        }
        name = d.string(forKey: "name") ?? "Player"
        theme = BoardTheme(rawValue: d.string(forKey: "theme") ?? "") ?? .walnut
        showLegal = d.object(forKey: "showLegal") == nil ? true : d.bool(forKey: "showLegal")
        showCoords = d.object(forKey: "showCoords") == nil ? true : d.bool(forKey: "showCoords")
        haptics = d.object(forKey: "haptics") == nil ? true : d.bool(forKey: "haptics")
        sounds = d.object(forKey: "sounds") == nil ? true : d.bool(forKey: "sounds")
        serverURL = d.string(forKey: "serverURL") ?? "ws://172.20.10.3:8080"
        level = d.string(forKey: "level") ?? "medium"
        color = d.string(forKey: "color") ?? "random"
        let m = d.integer(forKey: "minutes")
        minutes = m > 0 ? m : 10
    }

    var initials: String {
        let parts = name.split(separator: " ").prefix(2)
        let s = parts.compactMap { $0.first }.map { String($0) }.joined().uppercased()
        return s.isEmpty ? "P" : s
    }
}

enum Outcome: String, Codable {
    case win, loss, draw
}

struct GameRecord: Codable, Identifiable, Equatable {
    let id: String
    let date: Date
    let mode: String
    let level: String?
    let minutes: Int
    let opponentName: String
    let you: String
    let result: String
    let reason: String
    let outcome: Outcome
    let moves: [String]
    let ratingChange: Int? // nil for unrated games and older records
}

@MainActor
final class HistoryStore: ObservableObject {
    @Published private(set) var records: [GameRecord] = []
    private let key = "history.v1"

    init() {
        if let data = UserDefaults.standard.data(forKey: key),
           let list = try? JSONDecoder().decode([GameRecord].self, from: data) {
            records = list
        }
    }

    func add(_ r: GameRecord) {
        guard !records.contains(where: { $0.id == r.id }) else { return }
        records.insert(r, at: 0)
        if records.count > 300 { records.removeLast(records.count - 300) }
        save()
    }

    func clear() {
        records = []
        save()
    }

    private func save() {
        if let data = try? JSONEncoder().encode(records) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }

    var wins: Int { records.filter { $0.outcome == .win }.count }
    var losses: Int { records.filter { $0.outcome == .loss }.count }
    var draws: Int { records.filter { $0.outcome == .draw }.count }
}

enum AppTab: String, CaseIterable {
    case play, games, settings

    var title: String {
        switch self {
        case .play: "Play"
        case .games: "Games"
        case .settings: "Settings"
        }
    }
    var icon: String {
        switch self {
        case .play: "checkerboard.rectangle"
        case .games: "list.bullet"
        case .settings: "gearshape"
        }
    }
}

/// Screens pushed from the Play tab.
enum PlayRoute: Hashable {
    case computer, online, friend
}

/// Navigation state.
@MainActor
final class Router: ObservableObject {
    @Published var tab: AppTab = .play
    @Published var playPath: [PlayRoute] = []
    @Published var review: GameRecord?
}
