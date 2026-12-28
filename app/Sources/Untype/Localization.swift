import Foundation

enum UILanguage {
    case en, ru, uk

    static let current: UILanguage = {
        let code = (Locale.preferredLanguages.first ?? "en").lowercased()
        if code.hasPrefix("ru") { return .ru }
        if code.hasPrefix("uk") { return .uk }
        return .en
    }()
}

enum L10n {
    private static func pick(_ en: String, _ ru: String, _ uk: String) -> String {
        switch UILanguage.current {
        case .en: return en
        case .ru: return ru
        case .uk: return uk
        }
    }

    static var holdOrTap: String { pick("Hold or tap to talk", "Удерживайте или нажмите", "Утримуйте або натисніть") }
    static var change: String { pick("Change", "Изменить", "Змінити") }
    static var history: String { pick("History", "История", "Історія") }
    static var dictionary: String { pick("Dictionary", "Словарь", "Словник") }
    static var settings: String { pick("Settings", "Настройки", "Налаштування") }
    static var listening: String { pick("Listening", "Слушаю", "Слухаю") }
    static var dictate: String { pick("Dictate", "Диктовать", "Диктувати") }
    static var loadingEngine: String { pick("Loading engine…", "Загрузка движка…", "Завантаження рушія…") }
    static var transcribing: String { pick("Transcribing…", "Расшифровка…", "Розшифровка…") }
    static var stopAndPaste: String { pick("Stop & Paste", "Стоп и вставить", "Стоп і вставити") }
    static var noDictationsYet: String { pick("No dictations yet", "Диктовок пока нет", "Диктовок поки немає") }
    static var historyHint: String { pick("Click any entry to copy or expand.", "Нажмите на запись, чтобы скопировать.", "Натисніть на запис, щоб скопіювати.") }
    static func savedCount(_ n: Int) -> String {
        switch UILanguage.current {
        case .en: return "\(n) of 30 saved"
        case .ru: return "Сохранено \(n) из 30"
        case .uk: return "Збережено \(n) з 30"
        }
    }
    static func wordsCount(_ n: Int) -> String {
        switch UILanguage.current {
        case .en: return n == 1 ? "1 word" : "\(n) words"
        case .ru: return "\(n) сл."
        case .uk: return "\(n) сл."
        }
    }
    static var clearAll: String { pick("Clear all", "Очистить", "Очистити") }
    static var copied: String { pick("Copied", "Скопировано", "Скопійовано") }
    static var addWordPlaceholder: String { pick("Add word…", "Добавить слово…", "Додати слово…") }
    static var shortcut: String { pick("Shortcut", "Клавиша", "Клавіша") }
    static var languages: String { pick("Languages", "Языки", "Мови") }
    static var addLanguages: String { pick("Add languages", "Добавить языки", "Додати мови") }
    static var searchLanguages: String { pick("Search 75 languages", "Найти из 75 языков", "Знайти з 75 мов") }
    static var noMatchingLanguages: String { pick("No matching languages", "Языки не найдены", "Мови не знайдено") }
    static var savedOfflineMac: String { pick("Saved on this Mac for offline use.", "Сохраняются на Mac · Работают офлайн", "Зберігаються на Mac · Працюють офлайн") }
    static var launchAtLogin: String { pick("Launch at Login", "Автозапуск", "Автозапуск") }
    static var about: String { pick("About", "О приложении", "Про додаток") }
    static var permissions: String { pick("Permissions", "Доступы", "Доступи") }
    static var microphone: String { pick("Microphone", "Микрофон", "Мікрофон") }
    static var accessibility: String { pick("Accessibility", "Универсальный доступ", "Доступність") }
    static var on: String { pick("On", "Вкл", "Увімк") }
    static var off: String { pick("Off", "Выкл", "Вимк") }
    static var quitUntype: String { pick("Quit Untype", "Выйти из Untype", "Вийти з Untype") }
    static var sourceOnGitHub: String { pick("Source on GitHub", "Исходный код на GitHub", "Вихідний код на GitHub") }
    static var license: String { pick("License", "Лицензия", "Ліцензія") }
    static var cancel: String { pick("Cancel", "Отмена", "Скасувати") }
    static var pressShortcut: String { pick("Press a shortcut…", "Нажмите клавишу…", "Натисніть клавішу…") }
    static var shortcutChooseHint: String { pick("Choose one key or a combination. Hold for short phrases, tap for long dictations.", "Выберите одну клавишу или сочетание. Удерживайте или нажмите для старта.", "Виберіть одну клавішу або комбінацію. Утримуйте або натисніть для старту.") }
    static var shortcutInUse: String { pick("Shortcut in use", "Занято системой", "Зайнято системою") }
    static var tryAgain: String { pick("Try again", "Ещё раз", "Ще раз") }
    static var newShortcut: String { pick("New shortcut", "Новое сочетание", "Нове сполучення") }
    static var currentShortcut: String { pick("Current shortcut", "Текущая клавиша", "Поточна клавіша") }
    static var saveShortcut: String { pick("Save shortcut", "Сохранить", "Зберегти") }
    static var openSystemSettings: String { pick("Open System Settings", "Открыть Настройки", "Відкрити Налаштування") }
    static var systemDefaultMic: String { pick("System Default", "По умолчанию", "За замовчуванням") }
    static var autoLanguage: String { pick("Auto", "Авто", "Авто") }
    static var updates: String { pick("Updates", "Обновления", "Оновлення") }
    static var checkForUpdates: String { pick("Check", "Проверить", "Перевірити") }
    static var upToDate: String { pick("Up to date", "Актуальная", "Актуальна") }
    static func updateAvailable(_ ver: String) -> String {
        pick("Update \(ver) available", "Доступна версия \(ver)", "Доступна версія \(ver)")
    }
    static var downloadUpdate: String { pick("Update", "Обновить", "Оновити") }
    static var downloadingUpdate: String { pick("Downloading…", "Загрузка…", "Завантаження…") }
}
