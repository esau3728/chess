import SwiftUI
import UIKit

/// Full-screen flow: waiting for a game, then the game itself.
struct GameScreen: View {
    @EnvironmentObject var model: GameModel
    @EnvironmentObject var settings: AppSettings

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()
            switch model.phase {
            case .connecting:
                WaitingView(title: "Starting", since: nil, onCancel: model.cancel, alternative: nil)
            case .searching(let minutes, let since):
                WaitingView(title: "Finding an opponent", since: since, onCancel: model.cancel,
                            alternative: ("Play the computer instead", {
                                model.playComputer(level: settings.level, color: "random", minutes: minutes)
                            }))
            case .friendCode(let code, _):
                FriendCodeView(code: code, onCancel: model.cancel)
            case .playing, .idle:
                if let s = model.state {
                    GameView(state: s)
                } else {
                    WaitingView(title: "Starting", since: nil, onCancel: model.close, alternative: nil)
                }
            }
            ToastView(text: model.toast)
        }
        .preferredColorScheme(.dark)
    }
}

// MARK: - Waiting

struct WaitingView: View {
    let title: String
    let since: Date?
    let onCancel: () -> Void
    let alternative: (String, () -> Void)?

    var body: some View {
        VStack(spacing: 0) {
            Spacer()
            ProgressView().controlSize(.large).tint(Theme.muted)
            Text(title)
                .font(Theme.font(20, .semibold))
                .foregroundStyle(Theme.foreground)
                .padding(.top, 20)
            Spacer()
            VStack(spacing: 8) {
                if let since, let alternative {
                    TimelineView(.periodic(from: since, by: 1)) { ctx in
                        if ctx.date.timeIntervalSince(since) > 8 {
                            Button(alternative.0, action: alternative.1)
                                .buttonStyle(ShadButton(variant: .secondary))
                        }
                    }
                }
                Button("Cancel", action: onCancel)
                    .buttonStyle(ShadButton(variant: .ghost))
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 12)
        }
    }
}

struct FriendCodeView: View {
    let code: String
    let onCancel: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            Spacer()
            Text("Send this code to your friend")
                .font(Theme.font(16))
                .foregroundStyle(Theme.muted)
            Text(code)
                .font(Theme.mono(44, .semibold))
                .kerning(8)
                .foregroundStyle(Theme.foreground)
                .padding(.vertical, 20)
                .textSelection(.enabled)
            ShareLink(item: "Join my chess game with code \(code)") {
                Text("Share code")
            }
            .buttonStyle(ShadButton())
            .frame(width: 200)
            Spacer()
            Button("Cancel", action: onCancel)
                .buttonStyle(ShadButton(variant: .ghost))
                .padding(.horizontal, 16)
                .padding(.bottom, 12)
        }
    }
}

// MARK: - Game

struct GameView: View {
    let state: GameState
    @EnvironmentObject var model: GameModel
    @EnvironmentObject var settings: AppSettings

    @State private var selected: String?
    @State private var flipped = false
    @State private var pending: (from: String, to: String)?
    @State private var promotion: (from: String, to: String)?
    @State private var showResult = true
    @State private var confirmLeave = false
    @State private var confirmResign = false
    @State private var captured = UIScreen.main.isCaptured

    private var boardFlipped: Bool { (state.you == "b") != flipped }

    private var input: BoardInput {
        let pos = BoardPosition(fen: state.fen)
        let check = state.check ? pos.kingSquare(white: state.turn == "w") : nil
        let targets = (settings.showLegal && pending == nil) ? (selected.flatMap { state.moves[$0] } ?? []) : []
        return BoardInput(
            fen: state.fen, version: model.stateVersion, flipped: boardFlipped,
            lastFrom: state.lastFrom, lastTo: state.lastTo, selected: pending == nil ? selected : nil,
            targets: targets, checkSquare: check, pendingFrom: pending?.from, pendingTo: pending?.to,
            theme: settings.theme, showCoords: settings.showCoords)
    }

    var body: some View {
        let cap = BoardPosition(fen: state.fen).captured()
        let topColor = boardFlipped ? "w" : "b"
        let bottomColor = boardFlipped ? "b" : "w"
        let topIsMe = topColor == state.you

        VStack(spacing: 8) {
            topBar
            if state.drawOffer == "opponent" && !state.over { drawOfferBar }
            Spacer(minLength: 0)
            PlayerPanel(name: topIsMe ? state.yourName : state.opponentName,
                        rating: topIsMe ? state.yourRatingText : state.opponentRatingText,
                        online: topIsMe || state.opponentOnline,
                        taken: topColor == "w" ? cap.byWhite : cap.byBlack,
                        lead: topColor == "w" ? cap.lead : -cap.lead,
                        ms: state.clock(topColor),
                        running: !state.over && state.turn == topColor,
                        lowMs: state.lowTimeMs,
                        since: model.stateAt)
            boardArea
                .layoutPriority(1)
            PlayerPanel(name: topIsMe ? state.opponentName : state.yourName,
                        rating: topIsMe ? state.opponentRatingText : state.yourRatingText,
                        online: !topIsMe || state.opponentOnline,
                        taken: bottomColor == "w" ? cap.byWhite : cap.byBlack,
                        lead: bottomColor == "w" ? cap.lead : -cap.lead,
                        ms: state.clock(bottomColor),
                        running: !state.over && state.turn == bottomColor,
                        lowMs: state.lowTimeMs,
                        since: model.stateAt)
            Spacer(minLength: 0)
        }
        .padding(.bottom, 8)
        .overlay { promotionPicker }
        .overlay(alignment: .bottom) { resultPanel }
        .animation(.easeOut(duration: 0.2), value: state.over && showResult)
        .onChange(of: model.stateVersion) {
            pending = nil
            if !state.myTurn { selected = nil }
            if state.over { showResult = true }
        }
        .onChange(of: state.gameId) {
            selected = nil
            flipped = false
            showResult = true
        }
        .sensoryFeedback(.impact(weight: .light), trigger: settings.haptics ? state.history.count : 0)
        .onReceive(NotificationCenter.default.publisher(for: UIScreen.capturedDidChangeNotification)) { _ in
            captured = UIScreen.main.isCaptured
        }
        .confirmationDialog("Leave this game?", isPresented: $confirmLeave, titleVisibility: .visible) {
            Button("Resign and leave", role: .destructive) { model.close() }
        } message: {
            Text("Leaving counts as resigning.")
        }
        .confirmationDialog("Resign?", isPresented: $confirmResign, titleVisibility: .visible) {
            Button("Resign", role: .destructive) { model.resign() }
        }
    }

    // MARK: Top bar

    private var topBar: some View {
        HStack {
            Button {
                if state.over { model.close() } else { confirmLeave = true }
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 17, weight: .medium))
                    .foregroundStyle(Theme.muted)
                    .frame(width: 48, height: 44)
            }
            Spacer()
            Menu {
                if state.over {
                    Button("Show result", systemImage: "flag.checkered") { showResult = true }
                } else {
                    Button(state.drawOffer == "you" ? "Draw offered" : "Offer draw", systemImage: "equal") { model.offerDraw() }
                        .disabled(state.drawOffer == "you" || state.history.count < 2)
                    Button("Resign", systemImage: "flag", role: .destructive) { confirmResign = true }
                }
                Divider()
                Button("Flip board", systemImage: "arrow.up.arrow.down") { flipped.toggle() }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 17, weight: .medium))
                    .foregroundStyle(Theme.muted)
                    .frame(width: 48, height: 44)
            }
        }
        .padding(.horizontal, 4)
    }

    private var drawOfferBar: some View {
        HStack(spacing: 8) {
            Text("\(state.opponentName) offers a draw")
                .font(Theme.font(14, .medium))
                .foregroundStyle(Theme.foreground)
                .lineLimit(1)
            Spacer()
            Button("Decline") { model.declineDraw() }
                .buttonStyle(ShadButton(variant: .ghost, height: 34))
                .frame(width: 84)
            Button("Accept") { model.acceptDraw() }
                .buttonStyle(ShadButton(height: 34))
                .frame(width: 84)
        }
        .padding(.leading, 14)
        .padding(.trailing, 8)
        .padding(.vertical, 6)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .padding(.horizontal, 12)
    }

    // MARK: Board

    @ViewBuilder
    private var boardArea: some View {
        if captured {
            Text("Screen recording is on, so the board is hidden.")
                .font(Theme.font(15))
                .foregroundStyle(Theme.muted)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .aspectRatio(1, contentMode: .fit)
                .background(Theme.surface)
        } else {
            Board2DView(input: input, onTap: tap, onDrop: drop, canDrag: { state.myTurn && state.moves[$0] != nil })
                .frame(maxWidth: .infinity)
        }
    }

    private func tap(_ sq: String) {
        guard state.myTurn, pending == nil else { selected = nil; return }
        if let sel = selected, state.moves[sel]?.contains(sq) == true {
            attempt(sel, sq)
        } else if state.moves[sq] != nil {
            selected = (selected == sq) ? nil : sq
        } else {
            selected = nil
        }
    }

    private func drop(_ from: String, _ to: String) {
        guard state.myTurn, state.moves[from]?.contains(to) == true else { return }
        attempt(from, to)
    }

    private func attempt(_ from: String, _ to: String) {
        selected = nil
        let pos = BoardPosition(fen: state.fen)
        let isPawn = pos.pieces[from].map { $0.lowercased() == "p" } ?? false
        if isPawn, to.hasSuffix("8") || to.hasSuffix("1") {
            promotion = (from, to)
            return
        }
        pending = (from, to)
        model.move(from, to)
    }

    // MARK: Overlays

    @ViewBuilder
    private var promotionPicker: some View {
        if let p = promotion {
            ZStack {
                Color.black.opacity(0.5).ignoresSafeArea().onTapGesture { promotion = nil }
                HStack(spacing: 8) {
                    ForEach(["q", "r", "b", "n"], id: \.self) { t in
                        let piece: Character = state.you == "w" ? Character(t.uppercased()) : Character(t)
                        Button {
                            promotion = nil
                            pending = (p.from, p.to)
                            model.move(p.from, p.to, promotion: t)
                        } label: {
                            PieceView(piece: piece, size: 64)
                                .background(settings.theme.light, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                        }
                    }
                }
                .padding(12)
                .background(Theme.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
        }
    }

    @ViewBuilder
    private var resultPanel: some View {
        if state.over && showResult {
            ZStack(alignment: .bottom) {
                Color.black.opacity(0.4)
                    .ignoresSafeArea()
                    .onTapGesture { showResult = false }
                VStack(spacing: 0) {
                    Text(state.outcome == .win ? "You won" : state.outcome == .loss ? "You lost" : "Draw")
                        .font(Theme.font(26, .bold))
                        .foregroundStyle(Theme.foreground)
                    Text((state.reason ?? "").reasonText.capitalizedFirst)
                        .font(Theme.font(15))
                        .foregroundStyle(Theme.muted)
                        .padding(.top, 4)
                    if let change = state.ratingChange, let before = state.yourRating {
                        HStack(spacing: 8) {
                            Text(verbatim: "Rating \(before + change)")
                                .foregroundStyle(Theme.foreground)
                            Text(verbatim: change >= 0 ? "+\(change)" : "\(change)")
                                .foregroundStyle(change >= 0 ? Theme.primarySoft : Theme.muted)
                        }
                        .font(Theme.mono(17, .semibold))
                        .padding(.top, 12)
                    }
                    VStack(spacing: 8) {
                        if state.opponent == "bot" || state.opponentOnline {
                            Button(state.rematchYou ? "Waiting for \(state.opponentName)" :
                                    state.rematchOpponent ? "Accept rematch" : "Rematch") { model.rematch() }
                                .buttonStyle(ShadButton())
                                .disabled(state.rematchYou)
                                .opacity(state.rematchYou ? 0.6 : 1)
                        }
                        if model.canPlayAgain {
                            Button("New game") { model.playAgain() }
                                .buttonStyle(ShadButton(variant: .secondary))
                        }
                        Button("Close") { model.close() }
                            .buttonStyle(ShadButton(variant: .ghost))
                    }
                    .padding(.top, 20)
                }
                .padding(20)
                .frame(maxWidth: .infinity)
                .background(Theme.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .padding(.horizontal, 8)
                .padding(.bottom, 8)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
    }
}

extension String {
    var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}

// MARK: - Parts of the game screen

/// One player's card: badge, name, rating, captured pieces and clock on one line.
struct PlayerPanel: View {
    let name: String
    let rating: String?
    let online: Bool
    let taken: [Character]
    let lead: Int
    let ms: Double
    let running: Bool
    let lowMs: Double
    let since: Date

    var body: some View {
        // Under the name: the rating, plus the level for the computer
        // ("Computer · Medium" shows as "Computer" over "Medium · 1200").
        let parts = name.components(separatedBy: " · ")
        let title = parts.first ?? name
        let detail = (Array(parts.dropFirst()) + [rating].compactMap { $0 }).joined(separator: " · ")
        HStack(spacing: 10) {
            Text(String(title.prefix(1)).uppercased())
                .font(Theme.font(15, .semibold))
                .foregroundStyle(Theme.foreground)
                .frame(width: 36, height: 36)
                .background(Theme.surfaceHigh, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 6) {
                    Text(title)
                        .font(Theme.font(15, .semibold))
                        .foregroundStyle(Theme.foreground)
                        .lineLimit(1)
                    if !detail.isEmpty {
                        Text(detail)
                            .font(Theme.font(13))
                            .foregroundStyle(Theme.muted)
                            .lineLimit(1)
                    }
                    if !online {
                        Text("offline")
                            .font(Theme.font(12))
                            .foregroundStyle(Theme.destructive)
                    }
                }
                HStack(spacing: -6) {
                    ForEach(Array(taken.enumerated()), id: \.offset) { _, p in
                        PieceView(piece: p, size: 16)
                    }
                    if lead > 0 {
                        Text("+\(lead)")
                            .font(Theme.font(12, .medium))
                            .foregroundStyle(Theme.muted)
                            .padding(.leading, 9)
                    }
                }
                .frame(height: 16)
            }
            Spacer(minLength: 4)
            ClockText(ms: ms, running: running, lowMs: lowMs, since: since)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .padding(.horizontal, 8)
    }
}

struct ClockText: View {
    let ms: Double
    let running: Bool
    let lowMs: Double
    let since: Date

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.1)) { ctx in
            let left = running ? ms - ctx.date.timeIntervalSince(since) * 1000 : ms
            let low = running && left < lowMs
            Text(formatClock(left))
                .font(Theme.mono(20, .semibold))
                .lineLimit(1)
                .fixedSize()
                .foregroundStyle(running ? (low ? Theme.foreground : Theme.background) : Theme.muted)
                .padding(.horizontal, 10)
                .frame(minWidth: 80, minHeight: 36)
                .background(running ? (low ? Theme.destructive : Theme.foreground) : Theme.surfaceHigh,
                            in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
    }
}
