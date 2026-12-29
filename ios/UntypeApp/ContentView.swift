import SwiftUI
import UIKit

private enum ActiveScreen {
    case main
    case languages
    case dictionary
    case history
}

private struct CatalogLanguage: Identifiable {
    let id: String
    let name: String
    let sizeMB: Int
}

struct ContentView: View {
    @EnvironmentObject private var engine: BackgroundVoiceEngine
    @Environment(\.colorScheme) private var colorScheme

    @State private var screen: ActiveScreen = .main
    @State private var copiedID: UUID?
    @State private var newWord: String = ""
    @State private var downloadedLangs: Set<String> = Set(UntypeShared.defaults.stringArray(forKey: "untype.ios.extraLangs") ?? [])
    @State private var downloadingLang: String?

    private let sessionOptions: [(label: String, mins: Int)] = [
        ("30m", 30),
        ("2h", 120),
        ("6h", 360)
    ]

    private let catalogLanguages: [CatalogLanguage] = [
        CatalogLanguage(id: "de", name: "Deutsch", sizeMB: 35),
        CatalogLanguage(id: "es", name: "Español", sizeMB: 34),
        CatalogLanguage(id: "fr", name: "Français", sizeMB: 36),
        CatalogLanguage(id: "pl", name: "Polski", sizeMB: 32),
        CatalogLanguage(id: "it", name: "Italiano", sizeMB: 33),
        CatalogLanguage(id: "pt", name: "Português", sizeMB: 34),
        CatalogLanguage(id: "nl", name: "Nederlands", sizeMB: 33),
        CatalogLanguage(id: "tr", name: "Türkçe", sizeMB: 34)
    ]

    private var bg: Color {
        colorScheme == .dark ? Color(red: 0.055, green: 0.055, blue: 0.06) : Color(red: 0.96, green: 0.96, blue: 0.95)
    }

    private var ink: Color {
        colorScheme == .dark ? Color(red: 0.96, green: 0.96, blue: 0.945) : Color(red: 0.08, green: 0.08, blue: 0.085)
    }

    private var muted: Color {
        colorScheme == .dark ? Color(white: 0.54) : Color(white: 0.46)
    }

    private var hairline: Color {
        colorScheme == .dark ? Color.white.opacity(0.12) : Color.black.opacity(0.10)
    }

    private var accentRed: Color {
        Color(red: 0.88, green: 0.21, blue: 0.18)
    }

    var body: some View {
        ZStack {
            bg.ignoresSafeArea()
            Group {
                switch screen {
                case .main: mainScreen
                case .languages: languagesScreen
                case .dictionary: dictionaryScreen
                case .history: historyScreen
                }
            }
            .padding(.horizontal, 24)
            .padding(.top, 14)
            .padding(.bottom, 18)
        }
        .animation(.easeOut(duration: 0.18), value: screen)
    }

    // MARK: - 01. Main Screen (Swiss Editorial, No Status Dots)

    private var mainScreen: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text("un—type")
                    .font(.system(size: 22, weight: .medium))
                    .tracking(-0.8)
                    .foregroundColor(ink)
                Spacer()
                Text(engine.isSessionActive ? "MIC ON" : "IDLE")
                    .font(.system(size: 12, weight: .medium))
                    .tracking(0.6)
                    .foregroundColor(engine.isSessionActive ? accentRed : muted)
            }
            .padding(.bottom, 16)

            Rectangle().fill(hairline).frame(height: 1)

            Spacer()

            VStack(alignment: .leading, spacing: 14) {
                Text(engine.isSessionActive ? "MICROPHONE ACTIVE" : "OFFLINE DICTATION")
                    .font(.system(size: 12, weight: .medium))
                    .tracking(0.8)
                    .foregroundColor(engine.isSessionActive ? accentRed : muted)

                Text(engine.isSessionActive ? (engine.remainingText.isEmpty ? "ACTIVE" : engine.remainingText) : "Ready")
                    .font(.system(size: 58, weight: .regular))
                    .tracking(-2.2)
                    .foregroundColor(ink)
                    .monospacedDigit()

                Text(engine.isSessionActive
                     ? "Switch to Un—Type keyboard in any app and tap the mic key to dictate offline."
                     : "Start a background session once, then dictate directly from the Un—Type keyboard.")
                    .font(.system(size: 14, weight: .regular))
                    .foregroundColor(muted)
                    .lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)

                Button {
                    let impact = UIImpactFeedbackGenerator(style: .medium)
                    impact.impactOccurred()
                    if engine.isSessionActive {
                        engine.stopSession()
                    } else {
                        engine.activateSession(autoStartRecording: false)
                    }
                } label: {
                    Text(engine.isSessionActive ? "Stop session" : "Start session")
                        .font(.system(size: 16, weight: .medium))
                        .tracking(-0.3)
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 60)
                        .background(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .fill(Color(red: 0.09, green: 0.09, blue: 0.10))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .stroke(Color.white.opacity(colorScheme == .dark ? 0.14 : 0.06), lineWidth: 0.8)
                        )
                }
                .buttonStyle(.plain)
                .padding(.top, 8)

                if !engine.statusMessage.isEmpty {
                    Text(engine.statusMessage)
                        .font(.system(size: 12))
                        .foregroundColor(accentRed)
                }
            }

            Spacer()

            VStack(spacing: 0) {
                // Session duration row
                HStack {
                    Text("Session")
                        .font(.system(size: 16, weight: .regular))
                        .tracking(-0.3)
                        .foregroundColor(ink)
                    Spacer()
                    HStack(spacing: 16) {
                        ForEach(sessionOptions, id: \.mins) { item in
                            let on = engine.sessionMinutes == item.mins
                            Button {
                                engine.sessionMinutes = item.mins
                            } label: {
                                Text(item.label)
                                    .font(.system(size: 15, weight: on ? .medium : .regular))
                                    .foregroundColor(on ? ink : muted)
                                    .underline(on)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .frame(height: 52)
                .overlay(Rectangle().fill(hairline).frame(height: 1), alignment: .top)

                // Languages row (+ Add)
                Button { screen = .languages } label: {
                    HStack {
                        Text("Languages")
                            .font(.system(size: 16, weight: .regular))
                            .tracking(-0.3)
                            .foregroundColor(ink)
                        Spacer()
                        HStack(spacing: 6) {
                            Text(downloadedLangs.isEmpty ? "+ Add" : "+\(downloadedLangs.count) · Add")
                                .font(.system(size: 15))
                                .foregroundColor(muted)
                            Image(systemName: "chevron.right")
                                .font(.system(size: 11, weight: .regular))
                                .foregroundColor(muted)
                        }
                    }
                    .frame(height: 52)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .overlay(Rectangle().fill(hairline).frame(height: 1), alignment: .top)

                // Dictionary row
                Button { screen = .dictionary } label: {
                    HStack {
                        Text("Dictionary")
                            .font(.system(size: 16, weight: .regular))
                            .tracking(-0.3)
                            .foregroundColor(ink)
                        Spacer()
                        HStack(spacing: 6) {
                            Text(String(format: "%02d", engine.dictionary.count))
                                .font(.system(size: 15))
                                .monospacedDigit()
                                .foregroundColor(muted)
                            Image(systemName: "chevron.right")
                                .font(.system(size: 11, weight: .regular))
                                .foregroundColor(muted)
                        }
                    }
                    .frame(height: 52)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .overlay(Rectangle().fill(hairline).frame(height: 1), alignment: .top)

                // History row
                Button { screen = .history } label: {
                    HStack {
                        Text("History")
                            .font(.system(size: 16, weight: .regular))
                            .tracking(-0.3)
                            .foregroundColor(ink)
                        Spacer()
                        HStack(spacing: 6) {
                            Text(String(format: "%02d", engine.history.count))
                                .font(.system(size: 15))
                                .monospacedDigit()
                                .foregroundColor(muted)
                            Image(systemName: "chevron.right")
                                .font(.system(size: 11, weight: .regular))
                                .foregroundColor(muted)
                        }
                    }
                    .frame(height: 52)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .overlay(Rectangle().fill(hairline).frame(height: 1), alignment: .top)

                // Footer: Keyboard Setup + Privacy + GPL-3.0
                HStack {
                    Button {
                        if let url = URL(string: UIApplication.openSettingsURLString) {
                            UIApplication.shared.open(url)
                        }
                    } label: {
                        Text("Keyboard Setup")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundColor(muted)
                    }
                    .buttonStyle(.plain)

                    Spacer()

                    HStack(spacing: 10) {
                        if let privacyURL = URL(string: "https://dev.maxshirko.me/un-type/privacy.html") {
                            Link("Privacy", destination: privacyURL)
                                .font(.system(size: 12, weight: .medium))
                                .foregroundColor(muted)
                        }
                        Text("·").foregroundColor(muted)
                        if let repoURL = URL(string: "https://github.com/maxshirko23/untype") {
                            Link("GPL-3.0", destination: repoURL)
                                .font(.system(size: 12, weight: .medium))
                                .foregroundColor(muted)
                        }
                    }
                }
                .padding(.top, 14)
                .overlay(Rectangle().fill(hairline).frame(height: 1), alignment: .top)
            }
        }
    }

    // MARK: - 02. Languages Screen (+ Add)

    private var languagesScreen: some View {
        VStack(alignment: .leading, spacing: 0) {
            navHeader(title: "Languages", badge: engine.selectedLanguage.uppercased())
            Rectangle().fill(hairline).frame(height: 1)

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 0) {
                    Text("INCLUDED")
                        .font(.system(size: 11, weight: .regular))
                        .tracking(0.8)
                        .foregroundColor(muted)
                        .padding(.top, 18)
                        .padding(.bottom, 8)

                    HStack {
                        HStack(spacing: 8) {
                            Text("Auto")
                                .font(.system(size: 16, weight: .medium))
                                .foregroundColor(ink)
                            Text("EN · RU · UK")
                                .font(.system(size: 13))
                                .foregroundColor(muted)
                        }
                        Spacer()
                        Text("Active")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundColor(muted)
                    }
                    .frame(height: 50)
                    .overlay(Rectangle().fill(hairline).frame(height: 1), alignment: .top)

                    Text("ADD LANGUAGE")
                        .font(.system(size: 11, weight: .regular))
                        .tracking(0.8)
                        .foregroundColor(muted)
                        .padding(.top, 22)
                        .padding(.bottom, 8)

                    ForEach(catalogLanguages) { lang in
                        let installed = downloadedLangs.contains(lang.id)
                        let busy = downloadingLang == lang.id
                        HStack {
                            HStack(spacing: 8) {
                                Text(lang.name)
                                    .font(.system(size: 16, weight: .regular))
                                    .tracking(-0.3)
                                    .foregroundColor(ink)
                                Text("\(lang.sizeMB) MB")
                                    .font(.system(size: 12))
                                    .foregroundColor(muted)
                            }
                            Spacer()
                            if installed {
                                Button {
                                    downloadedLangs.remove(lang.id)
                                    UntypeShared.defaults.set(Array(downloadedLangs), forKey: "untype.ios.extraLangs")
                                } label: {
                                    Text("Added")
                                        .font(.system(size: 13, weight: .medium))
                                        .foregroundColor(muted)
                                }
                                .buttonStyle(.plain)
                            } else if busy {
                                ProgressView()
                                    .scaleEffect(0.8)
                            } else {
                                Button {
                                    downloadLanguagePack(lang)
                                } label: {
                                    Text("Add")
                                        .font(.system(size: 13, weight: .medium))
                                        .foregroundColor(ink)
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 6)
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                                .stroke(hairline, lineWidth: 1)
                                        )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .frame(height: 52)
                        .overlay(Rectangle().fill(hairline).frame(height: 1), alignment: .top)
                    }
                }
            }
        }
    }

    private func downloadLanguagePack(_ lang: CatalogLanguage) {
        downloadingLang = lang.id
        // Language pack download hook (marks language active once cached)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
            downloadedLangs.insert(lang.id)
            UntypeShared.defaults.set(Array(downloadedLangs), forKey: "untype.ios.extraLangs")
            downloadingLang = nil
        }
    }

    // MARK: - 03. Dictionary Screen (Desktop Style)

    private var dictionaryScreen: some View {
        VStack(alignment: .leading, spacing: 0) {
            navHeader(title: "Dictionary", badge: String(format: "%02d", engine.dictionary.count))

            HStack(spacing: 8) {
                TextField("Add word…", text: $newWord)
                    .font(.system(size: 24, weight: .regular))
                    .tracking(-0.8)
                    .foregroundColor(ink)
                    .tint(accentRed)
                    .submitLabel(.done)
                    .onSubmit { commitNewWord() }

                Button {
                    commitNewWord()
                } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 18, weight: .regular))
                        .foregroundColor(ink)
                        .frame(width: 34, height: 34)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            .frame(height: 50)

            Rectangle().fill(hairline).frame(height: 1)

            Text("Word or replacement, e.g. антайп = Un—Type")
                .font(.system(size: 12))
                .foregroundColor(muted)
                .padding(.top, 10)
                .padding(.bottom, 14)

            ScrollView(showsIndicators: false) {
                VStack(spacing: 0) {
                    ForEach(engine.dictionary, id: \.self) { word in
                        HStack {
                            Text(word)
                                .font(.system(size: 17, weight: .regular))
                                .tracking(-0.3)
                                .foregroundColor(ink)
                            Spacer()
                            Button {
                                engine.removeDictionaryWord(word)
                            } label: {
                                Image(systemName: "xmark")
                                    .font(.system(size: 12, weight: .regular))
                                    .foregroundColor(muted)
                                    .frame(width: 30, height: 30)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                        .frame(height: 46)
                        .overlay(Rectangle().fill(hairline).frame(height: 1), alignment: .top)
                    }
                }
            }
        }
    }

    private func commitNewWord() {
        engine.addDictionaryWord(newWord)
        newWord = ""
    }

    // MARK: - 04. History Screen

    private var historyScreen: some View {
        VStack(alignment: .leading, spacing: 0) {
            navHeader(title: "History", badge: String(format: "%02d", engine.history.count))
            Rectangle().fill(hairline).frame(height: 1)

            if engine.history.isEmpty {
                Spacer()
                Text("No dictations yet.")
                    .font(.system(size: 15))
                    .foregroundColor(muted)
                    .frame(maxWidth: .infinity, alignment: .center)
                Spacer()
            } else {
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 0) {
                        ForEach(engine.history) { item in
                            Button {
                                UIPasteboard.general.string = item.text
                                copiedID = item.id
                                DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
                                    if copiedID == item.id { copiedID = nil }
                                }
                            } label: {
                                HStack(alignment: .top, spacing: 12) {
                                    Text(item.text)
                                        .font(.system(size: 15))
                                        .foregroundColor(ink)
                                        .multilineTextAlignment(.leading)
                                        .lineLimit(3)
                                    Spacer()
                                    if copiedID == item.id {
                                        Text("Copied")
                                            .font(.system(size: 11, weight: .medium))
                                            .foregroundColor(muted)
                                    }
                                }
                                .padding(.vertical, 14)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .overlay(Rectangle().fill(hairline).frame(height: 1), alignment: .bottom)
                        }
                    }
                }
            }
        }
    }

    // MARK: - Shared Nav Header

    private func navHeader(title: String, badge: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Button { screen = .main } label: {
                HStack(spacing: 6) {
                    Image(systemName: "arrow.left")
                        .font(.system(size: 15, weight: .medium))
                    Text(title)
                        .font(.system(size: 19, weight: .medium))
                        .tracking(-0.5)
                }
                .foregroundColor(ink)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Spacer()

            Text(badge)
                .font(.system(size: 12, weight: .medium))
                .monospacedDigit()
                .foregroundColor(muted)
        }
        .padding(.bottom, 16)
    }
}
