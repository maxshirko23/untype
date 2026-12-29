import SwiftUI
import UIKit

struct ContentView: View {
    @EnvironmentObject private var engine: BackgroundVoiceEngine
    @Environment(\.colorScheme) private var colorScheme
    @State private var copiedID: UUID?
    @State private var newWord: String = ""

    private let sessionOptions: [(label: String, mins: Int)] = [
        ("30 м", 30),
        ("2 ч", 120),
        ("6 ч", 360)
    ]

    private let languageOptions: [(label: String, code: String)] = [
        ("Авто", "auto"),
        ("RU", "ru"),
        ("UK", "uk"),
        ("EN", "en")
    ]

    private var bgColor: Color {
        colorScheme == .dark ? Color(red: 0.04, green: 0.04, blue: 0.04) : Color(red: 0.965, green: 0.965, blue: 0.955)
    }

    private var cardColor: Color {
        colorScheme == .dark ? Color(red: 0.10, green: 0.10, blue: 0.105) : Color.white
    }

    private var primaryText: Color {
        colorScheme == .dark ? Color(red: 0.95, green: 0.95, blue: 0.94) : Color(red: 0.09, green: 0.09, blue: 0.09)
    }

    private var secondaryText: Color {
        colorScheme == .dark ? Color(white: 0.56) : Color(white: 0.45)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                headerView
                sessionCard
                controlsCard
                dictionaryCard
                keyboardSetupCard
                if !engine.history.isEmpty {
                    historySection
                }
                legalFooter
            }
            .padding(.horizontal, 20)
            .padding(.top, 18)
            .padding(.bottom, 36)
        }
        .background(bgColor.ignoresSafeArea())
    }

    private var headerView: some View {
        HStack(alignment: .center) {
            Text("un—type")
                .font(.system(size: 24, weight: .semibold, design: .default))
                .tracking(-0.6)
                .foregroundColor(primaryText)

            Spacer()

            HStack(spacing: 6) {
                Circle()
                    .fill(engine.isSessionActive ? Color(red: 0.18, green: 0.78, blue: 0.42) : Color.gray.opacity(0.4))
                    .frame(width: 8, height: 8)
                Text(engine.isSessionActive ? "Активна · \(engine.remainingText)" : "Ожидание")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(secondaryText)
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 6)
            .background(cardColor)
            .clipShape(Capsule())
        }
    }

    private var sessionCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            if engine.isSessionActive {
                HStack(spacing: 10) {
                    Circle()
                        .fill(Color(red: 0.92, green: 0.25, blue: 0.22))
                        .frame(width: 11, height: 11)
                    Text("Микрофон активен")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundColor(primaryText)
                    Spacer()
                    Text(engine.remainingText)
                        .font(.system(size: 14, weight: .medium))
                        .foregroundColor(secondaryText)
                }
            }

            Text(engine.isSessionActive
                 ? "Фоновая диктовка включена. Вернись в любой чат и нажми кнопку микрофона на клавиатуре Un—Type."
                 : "Запусти фоновую сессию, чтобы диктовать прямо с клавиатуры Un—Type без переключения приложений.")
                .font(.system(size: 14, weight: .regular))
                .foregroundColor(secondaryText)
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
                HStack(spacing: 10) {
                    Circle()
                        .fill(engine.isSessionActive ? Color(red: 0.92, green: 0.25, blue: 0.22) : Color.white)
                        .frame(width: 9, height: 9)
                    Text(engine.isSessionActive ? "Остановить" : "Запустить сессию")
                        .font(.system(size: 16, weight: .medium))
                        .tracking(-0.2)
                }
                .foregroundColor(.white)
                .frame(maxWidth: .infinity)
                .frame(height: 54)
                .background(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(Color(red: 0.12, green: 0.12, blue: 0.125))
                )
            }
            .buttonStyle(.plain)

            if !engine.statusMessage.isEmpty {
                Text(engine.statusMessage)
                    .font(.system(size: 12))
                    .foregroundColor(Color(red: 0.92, green: 0.25, blue: 0.22))
            }
        }
        .padding(18)
        .background(cardColor)
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private var controlsCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 8) {
                Text("ФОНОВАЯ СЕССИЯ")
                    .font(.system(size: 11, weight: .semibold))
                    .tracking(0.8)
                    .foregroundColor(secondaryText)

                HStack(spacing: 8) {
                    ForEach(sessionOptions, id: \.mins) { item in
                        let selected = engine.sessionMinutes == item.mins
                        Button {
                            engine.sessionMinutes = item.mins
                        } label: {
                            Text(item.label)
                                .font(.system(size: 14, weight: .medium))
                                .frame(maxWidth: .infinity)
                                .frame(height: 38)
                                .foregroundColor(selected ? (colorScheme == .dark ? .black : .white) : primaryText)
                                .background(
                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        .fill(selected ? primaryText : bgColor)
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            VStack(alignment: .leading, spacing: 8) {
                Text("ЯЗЫК")
                    .font(.system(size: 11, weight: .semibold))
                    .tracking(0.8)
                    .foregroundColor(secondaryText)

                HStack(spacing: 8) {
                    ForEach(languageOptions, id: \.code) { item in
                        let selected = engine.selectedLanguage == item.code
                        Button {
                            engine.selectedLanguage = item.code
                        } label: {
                            Text(item.label)
                                .font(.system(size: 14, weight: .medium))
                                .frame(maxWidth: .infinity)
                                .frame(height: 38)
                                .foregroundColor(selected ? (colorScheme == .dark ? .black : .white) : primaryText)
                                .background(
                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        .fill(selected ? primaryText : bgColor)
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .padding(18)
        .background(cardColor)
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private var dictionaryCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("СЛОВАРЬ")
                    .font(.system(size: 11, weight: .semibold))
                    .tracking(0.8)
                    .foregroundColor(secondaryText)
                Spacer()
                if !engine.dictionary.isEmpty {
                    Text("\(engine.dictionary.count)")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(secondaryText)
                }
            }

            HStack(spacing: 8) {
                TextField("Слово или антайп = Un—Type", text: $newWord)
                    .font(.system(size: 14))
                    .foregroundColor(primaryText)
                    .padding(.horizontal, 12)
                    .frame(height: 40)
                    .background(bgColor)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .submitLabel(.done)
                    .onSubmit { commitNewWord() }

                Button {
                    commitNewWord()
                } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(colorScheme == .dark ? .black : .white)
                        .frame(width: 40, height: 40)
                        .background(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(primaryText)
                        )
                }
                .buttonStyle(.plain)
            }

            if !engine.dictionary.isEmpty {
                VStack(spacing: 6) {
                    ForEach(engine.dictionary, id: \.self) { word in
                        HStack {
                            Text(word)
                                .font(.system(size: 14, weight: .medium))
                                .foregroundColor(primaryText)
                            Spacer()
                            Button {
                                engine.removeDictionaryWord(word)
                            } label: {
                                Image(systemName: "xmark")
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundColor(secondaryText)
                                    .frame(width: 28, height: 28)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(bgColor)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                }
            } else {
                Text("Добавь имена, бренды или замены вида «тильда = Tilda» — модель будет узнавать и писать их точно.")
                    .font(.system(size: 12))
                    .foregroundColor(secondaryText)
            }
        }
        .padding(18)
        .background(cardColor)
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private func commitNewWord() {
        engine.addDictionaryWord(newWord)
        newWord = ""
    }

    private var keyboardSetupCard: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Клавиатура Un—Type")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(primaryText)
                Text("Настройки → Клавиатуры → Un—Type → Полный доступ")
                    .font(.system(size: 12))
                    .foregroundColor(secondaryText)
            }
            Spacer()
            Button {
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    UIApplication.shared.open(url)
                }
            } label: {
                Text("Открыть")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(primaryText)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(bgColor)
                    .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
            }
            .buttonStyle(.plain)
        }
        .padding(16)
        .background(cardColor)
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private var historySection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("ИСТОРИЯ")
                .font(.system(size: 11, weight: .semibold))
                .tracking(0.8)
                .foregroundColor(secondaryText)
                .padding(.horizontal, 4)

            VStack(spacing: 8) {
                ForEach(engine.history) { item in
                    Button {
                        UIPasteboard.general.string = item.text
                        copiedID = item.id
                        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
                            if copiedID == item.id { copiedID = nil }
                        }
                    } label: {
                        HStack(alignment: .top, spacing: 10) {
                            Text(item.text)
                                .font(.system(size: 14))
                                .foregroundColor(primaryText)
                                .multilineTextAlignment(.leading)
                                .lineLimit(3)
                            Spacer()
                            if copiedID == item.id {
                                Text("Скопировано")
                                    .font(.system(size: 11, weight: .medium))
                                    .foregroundColor(secondaryText)
                            }
                        }
                        .padding(14)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(cardColor)
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var legalFooter: some View {
        HStack(spacing: 16) {
            if let privacyURL = URL(string: "https://dev.maxshirko.me/un-type/privacy.html") {
                Link("Приватность", destination: privacyURL)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(secondaryText)
            }
            Text("·")
                .foregroundColor(secondaryText)
            if let repoURL = URL(string: "https://github.com/maxshirko23/untype") {
                Link("Лицензия GPL-3.0 · GitHub", destination: repoURL)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(secondaryText)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 6)
    }
}
