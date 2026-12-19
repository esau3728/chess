import GoogleSignInSwift
import SwiftUI

// MARK: - Games

struct HistoryView: View {
    @EnvironmentObject var history: HistoryStore
    @EnvironmentObject var router: Router
    @State private var confirmClear = false

    var body: some View {
        Group {
            if history.records.isEmpty {
                Text("No games yet")
                    .font(Theme.font(15))
                    .foregroundStyle(Theme.muted)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView(showsIndicators: false) {
                    LazyVStack(spacing: 8) {
                        ForEach(history.records) { r in
                            GameRow(record: r).onTapGesture { router.review = r }
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                    .padding(.bottom, 24)
                }
            }
        }
        .screenBackground()
        .navigationTitle("Games")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if !history.records.isEmpty {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Clear") { confirmClear = true }
                        .font(Theme.font(15))
                        .foregroundStyle(Theme.muted)
                }
            }
        }
        .confirmationDialog("Clear the list of games?", isPresented: $confirmClear, titleVisibility: .visible) {
            Button("Clear", role: .destructive) { history.clear() }
        }
    }
}

struct GameRow: View {
    let record: GameRecord

    private var result: (String, Color) {
        switch record.outcome {
        case .win: ("Won", Theme.primarySoft)
        case .loss: ("Lost", Theme.faint)
        case .draw: ("Draw", Theme.muted)
        }
    }

    var body: some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 3) {
                Text(record.opponentName)
                    .font(Theme.font(16, .medium))
                    .foregroundStyle(Theme.foreground)
                    .lineLimit(1)
                Text("\(record.reason.reasonText.capitalizedFirst) · \(record.minutes) min")
                    .font(Theme.font(13))
                    .foregroundStyle(Theme.muted)
                    .lineLimit(1)
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 3) {
                HStack(spacing: 6) {
                    Text(result.0)
                        .font(Theme.font(15, .semibold))
                        .foregroundStyle(result.1)
                    if let c = record.ratingChange {
                        Text(verbatim: c >= 0 ? "+\(c)" : "\(c)")
                            .font(Theme.mono(13, .medium))
                            .foregroundStyle(Theme.muted)
                    }
                }
                Text(record.date, format: .dateTime.day().month(.abbreviated))
                    .font(Theme.font(13))
                    .foregroundStyle(Theme.faint)
            }
        }
        .padding(.horizontal, 16)
        .frame(height: 68)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .contentShape(Rectangle())
    }
}

struct GameReviewView: View {
    let record: GameRecord

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(record.opponentName)
                        .font(Theme.font(22, .semibold))
                        .foregroundStyle(Theme.foreground)
                    Text("\(record.result) · \(record.reason.reasonText.capitalizedFirst) · you had \(record.you == "w" ? "white" : "black")")
                        .font(Theme.font(14))
                        .foregroundStyle(Theme.muted)
                }
                LazyVGrid(columns: [GridItem(.fixed(36), alignment: .leading), GridItem(.flexible(), alignment: .leading), GridItem(.flexible(), alignment: .leading)], spacing: 10) {
                    ForEach(Array(stride(from: 0, to: record.moves.count, by: 2)), id: \.self) { i in
                        Text("\(i / 2 + 1)").foregroundStyle(Theme.faint)
                        Text(record.moves[i]).foregroundStyle(Theme.foreground)
                        Text(i + 1 < record.moves.count ? record.moves[i + 1] : "").foregroundStyle(Theme.foreground)
                    }
                }
                .font(Theme.mono(15, .regular))
            }
            .padding(20)
        }
        .background(Theme.background.ignoresSafeArea())
        .preferredColorScheme(.dark)
    }
}

// MARK: - Settings

struct SettingsView: View {
    @EnvironmentObject var settings: AppSettings
    @EnvironmentObject var model: GameModel

    var body: some View {
        Form {
            Section {
                if let a = model.account {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(a.name ?? "Google account")
                            .font(Theme.font(16, .medium))
                            .foregroundStyle(Theme.foreground)
                        if let email = a.email {
                            Text(email)
                                .font(Theme.font(14))
                                .foregroundStyle(Theme.muted)
                        }
                    }
                    .padding(.vertical, 2)
                    Button("Sign out", role: .destructive) { model.signOut() }
                        .disabled(model.inGame)
                } else if model.signingIn {
                    HStack(spacing: 10) {
                        ProgressView()
                        Text("Signing in")
                            .foregroundStyle(Theme.muted)
                    }
                } else {
                    GoogleSignInButton(scheme: .light, style: .wide) { model.signInWithGoogle() }
                        .listRowInsets(EdgeInsets(top: 10, leading: 12, bottom: 10, trailing: 12))
                }
            } header: {
                Text("Account")
            } footer: {
                if model.account == nil {
                    Text("Sign in to keep your rating if you change or reset your phone.")
                }
            }
            .listRowBackground(Theme.surface)

            Section("Name") {
                TextField("Your name", text: $settings.name)
                    .onChange(of: settings.name) {
                        if settings.name.count > 20 { settings.name = String(settings.name.prefix(20)) }
                    }
            }
            .listRowBackground(Theme.surface)

            Section("Board") {
                HStack(spacing: 12) {
                    ForEach(BoardTheme.allCases) { t in
                        Button { settings.theme = t } label: {
                            VStack(spacing: 6) {
                                BoardSwatch(theme: t)
                                    .frame(width: 48, height: 48)
                                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                                    .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous)
                                        .stroke(settings.theme == t ? Theme.primarySoft : .clear, lineWidth: 2))
                                Text(t.name)
                                    .font(Theme.font(12, settings.theme == t ? .medium : .regular))
                                    .foregroundStyle(settings.theme == t ? Theme.foreground : Theme.muted)
                            }
                        }
                        .buttonStyle(.plain)
                        .frame(maxWidth: .infinity)
                    }
                }
                .padding(.vertical, 6)
                Toggle("Legal move dots", isOn: $settings.showLegal)
                Toggle("Coordinates", isOn: $settings.showCoords)
                Toggle("Sounds", isOn: $settings.sounds)
                Toggle("Vibrate on moves", isOn: $settings.haptics)
            }
            .listRowBackground(Theme.surface)

            Section("Server") {
                TextField("ws://…", text: $settings.serverURL)
                    .font(Theme.mono(14, .regular))
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .keyboardType(.URL)
            }
            .listRowBackground(Theme.surface)
        }
        .font(Theme.font(16))
        .tint(Theme.primary)
        .scrollContentBackground(.hidden)
        .screenBackground()
        .navigationTitle("Settings")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct BoardSwatch: View {
    let theme: BoardTheme
    var body: some View {
        Canvas { ctx, size in
            let s = size.width / 4
            for r in 0..<4 {
                for f in 0..<4 {
                    let rect = CGRect(x: CGFloat(f) * s, y: CGFloat(r) * s, width: s, height: s)
                    ctx.fill(Path(rect), with: .color((r + f) % 2 == 0 ? theme.light : theme.dark))
                }
            }
        }
    }
}
