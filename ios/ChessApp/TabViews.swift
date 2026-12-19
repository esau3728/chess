import SwiftUI

let timeControls = [1, 3, 5, 10, 15, 30]

// MARK: - Play

struct PlayHomeView: View {
    @EnvironmentObject var router: Router
    @EnvironmentObject var settings: AppSettings
    @EnvironmentObject var model: GameModel

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 12) {
                profileCard
                    .padding(.bottom, 8)
                option("Computer", "\(settings.level.capitalized) · \(settings.minutes) min", piece: "n") {
                    router.playPath = [.computer]
                }
                option("Online", "Anyone · \(settings.minutes) min", piece: "K") {
                    router.playPath = [.online]
                }
                option("Friend", "Invite or join with a code", piece: "P") {
                    router.playPath = [.friend]
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
        }
        .screenBackground()
        .navigationTitle("Chess")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var profileCard: some View {
        let p = model.profile
        let games = p?.games ?? 0
        return HStack(spacing: 14) {
            Text(settings.initials)
                .font(Theme.font(18, .semibold))
                .foregroundStyle(Theme.foreground)
                .frame(width: 48, height: 48)
                .background(Theme.surfaceHigh, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            VStack(alignment: .leading, spacing: 3) {
                Text(settings.name)
                    .font(Theme.font(18, .semibold))
                    .foregroundStyle(Theme.foreground)
                    .lineLimit(1)
                Text(games == 0 ? "No rated games yet" : "\(games) rated game\(games == 1 ? "" : "s")")
                    .font(Theme.font(14))
                    .foregroundStyle(Theme.muted)
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 2) {
                Text(ratingText(p?.rating, p?.provisional ?? true) ?? "–")
                    .font(Theme.mono(22, .semibold))
                    .foregroundStyle(Theme.foreground)
                Text("Rating")
                    .font(Theme.font(13))
                    .foregroundStyle(Theme.muted)
            }
        }
        .padding(16)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private func option(_ title: String, _ detail: String, piece: Character, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(title)
                        .font(Theme.font(20, .semibold))
                        .foregroundStyle(Theme.foreground)
                    Text(detail)
                        .font(Theme.font(14))
                        .foregroundStyle(Theme.muted)
                }
                Spacer()
                PieceView(piece: piece, size: 64)
            }
            .padding(.leading, 20)
            .padding(.trailing, 12)
            .frame(height: 96)
            .background(Theme.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

struct MinutesField: View {
    @Binding var minutes: Int
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            FieldLabel(text: "Minutes each")
            ShadTabs(options: timeControls.map { ($0, "\($0)") }, selection: $minutes)
        }
    }
}

struct ComputerSetupView: View {
    @EnvironmentObject var model: GameModel
    @EnvironmentObject var settings: AppSettings

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            VStack(alignment: .leading, spacing: 8) {
                FieldLabel(text: "Level")
                ShadTabs(options: [("easy", "Easy"), ("medium", "Medium"), ("hard", "Hard")], selection: $settings.level)
            }
            VStack(alignment: .leading, spacing: 8) {
                FieldLabel(text: "You play")
                ShadTabs(options: [("w", "White"), ("random", "Random"), ("b", "Black")], selection: $settings.color)
            }
            MinutesField(minutes: $settings.minutes)
            Spacer()
            Button("Start") {
                model.playComputer(level: settings.level, color: settings.color, minutes: settings.minutes)
            }
            .buttonStyle(ShadButton())
        }
        .padding(16)
        .screenBackground()
        .navigationTitle("Computer")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct OnlineSetupView: View {
    @EnvironmentObject var model: GameModel
    @EnvironmentObject var settings: AppSettings

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            MinutesField(minutes: $settings.minutes)
            Spacer()
            Button("Find opponent") { model.findQuick(minutes: settings.minutes) }
                .buttonStyle(ShadButton())
        }
        .padding(16)
        .screenBackground()
        .navigationTitle("Online")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct FriendSetupView: View {
    @EnvironmentObject var model: GameModel
    @EnvironmentObject var settings: AppSettings
    @State private var code = ""
    @FocusState private var codeFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            MinutesField(minutes: $settings.minutes)
            Button("Create code") { model.createFriendGame(minutes: settings.minutes) }
                .buttonStyle(ShadButton())

            HStack(spacing: 12) {
                Rectangle().fill(Theme.surfaceHigh).frame(height: 1)
                Text("or").font(Theme.font(13)).foregroundStyle(Theme.faint)
                Rectangle().fill(Theme.surfaceHigh).frame(height: 1)
            }

            VStack(alignment: .leading, spacing: 8) {
                FieldLabel(text: "Friend's code")
                HStack(spacing: 8) {
                    TextField("", text: $code, prompt: Text("ABC123").foregroundColor(Theme.faint))
                        .font(Theme.mono(18))
                        .kerning(3)
                        .textInputAutocapitalization(.characters)
                        .autocorrectionDisabled()
                        .focused($codeFocused)
                        .foregroundStyle(Theme.foreground)
                        .padding(.horizontal, 12)
                        .frame(height: 48)
                        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .stroke(codeFocused ? Theme.primarySoft : Theme.surfaceHigh))
                        .onChange(of: code) {
                            let clean = String(code.uppercased().filter { $0.isLetter || $0.isNumber }.prefix(6))
                            if clean != code { code = clean }
                        }
                    Button("Join") {
                        codeFocused = false
                        model.joinFriendGame(code: code)
                    }
                    .buttonStyle(ShadButton(variant: .secondary))
                    .frame(width: 96)
                    .disabled(code.count != 6)
                    .opacity(code.count == 6 ? 1 : 0.5)
                }
            }
            Spacer()
        }
        .padding(16)
        .screenBackground()
        .navigationTitle("Friend")
        .navigationBarTitleDisplayMode(.inline)
    }
}
