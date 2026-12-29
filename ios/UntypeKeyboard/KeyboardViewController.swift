import UIKit

final class KeyboardViewController: UIInputViewController {
    private enum LayoutMode {
        case en, ru, uk, numbers, symbols
    }

    private var heightConstraint: NSLayoutConstraint?

    // Top dictation bar
    private let topBar = UIView()
    private let langButton = UIButton(type: .system)
    private let dictateButton = UIButton(type: .custom)
    private let pulseLayer = UIView()
    private let micIcon = UIImageView()
    private let hintLabel = UILabel()
    private let modeToggleButton = UIButton(type: .system)

    // Full keyboard container (hidden in compact 1-key mode)
    private let keysStack = UIStackView()
    // Compact mode globe button (shown only in compact 1-key mode)
    private let compactGlobeButton = UIButton(type: .system)

    private var layoutMode: LayoutMode = .en
    private var lastAlphaMode: LayoutMode = .en
    private var isShifted: Bool = true
    private var isCompactMode: Bool = UserDefaults.standard.bool(forKey: "untype.compact")   // the keyboard's own storage, no Full Access needed
    private var isLetters: Bool { layoutMode != .numbers && layoutMode != .symbols }

    private var consumedChunkIDs: Set<String> = []
    private var observersRegistered = false
    private var isOnScreen = false
    private var keysBottom: NSLayoutConstraint?
    private var pollTimer: Timer?
    private var deleteRepeatTimer: Timer?
    private var hintHideWorkItem: DispatchWorkItem?

    private let impactLight = UIImpactFeedbackGenerator(style: .light)
    private let impactMedium = UIImpactFeedbackGenerator(style: .medium)

    /// Ours is on the bar: tells iOS not to add its own microphone.
    override var hasDictationKey: Bool {
        get { true }
        set { }
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        if let lang = Locale.preferredLanguages.first?.lowercased() {
            if lang.hasPrefix("ru") { layoutMode = .ru; lastAlphaMode = .ru }
            else if lang.hasPrefix("uk") { layoutMode = .uk; lastAlphaMode = .uk }
        }
        setupHeight()
        setupUI()
        rebuildKeys()
        updateHeight()
        registerDarwinObservers()
        refreshDictationState()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        isOnScreen = true
        refreshDictationState()
        consumeTranscribedTextIfNeeded()
        startPollTimer()
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        isOnScreen = false
        pollTimer?.invalidate()
        pollTimer = nil
        stopDeleteRepeat()
    }

    deinit {
        if observersRegistered {
            let center = CFNotificationCenterGetDarwinNotifyCenter()
            let selfPtr = Unmanaged.passUnretained(self).toOpaque()
            CFNotificationCenterRemoveEveryObserver(center, selfPtr)
        }
    }

    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        applyTheme()
        rebuildKeys()
        refreshDictationState()
    }

    // MARK: - Self-Sizing Height (264pt Full / 66pt Compact 1-Key)

    private func setupHeight() {
        inputView?.allowsSelfSizing = true
        let hc = view.heightAnchor.constraint(equalToConstant: 264)
        hc.priority = UILayoutPriority(999)
        hc.isActive = true
        self.heightConstraint = hc
    }

    private func updateHeight() {
        // Update constraints in conflict-free order so iOS resizes inputView reliably on the very first tap.
        if isCompactMode {
            keysBottom?.isActive = false
            keysStack.isHidden = true
            heightConstraint?.constant = 66
        } else {
            heightConstraint?.constant = 264
            keysBottom?.isActive = true
            keysStack.isHidden = false
        }
        langButton.isHidden = isCompactMode
        compactGlobeButton.isHidden = !isCompactMode

        let toggleIcon = isCompactMode ? "keyboard" : "chevron.down"
        let cfg = UIImage.SymbolConfiguration(pointSize: 15, weight: .medium)
        modeToggleButton.setImage(UIImage(systemName: toggleIcon, withConfiguration: cfg), for: .normal)

        view.setNeedsUpdateConstraints()
        inputView?.setNeedsUpdateConstraints()
        inputView?.setNeedsLayout()
        UIView.performWithoutAnimation {
            self.view.superview?.layoutIfNeeded()
            self.view.layoutIfNeeded()
        }
    }

    // MARK: - UI Setup

    private func setupUI() {
        view.backgroundColor = .clear

        // Top Bar
        topBar.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(topBar)

        // Language switch (EN / RU / UK) — visible in full keyboard mode
        langButton.translatesAutoresizingMaskIntoConstraints = false
        langButton.titleLabel?.font = UIFont.systemFont(ofSize: 13, weight: .semibold)
        langButton.layer.cornerRadius = 10
        langButton.layer.cornerCurve = .continuous
        langButton.addTarget(self, action: #selector(handleLangSwitch), for: .touchUpInside)
        topBar.addSubview(langButton)

        // Compact-mode Globe (left side, visible only in 1-key compact mode)
        compactGlobeButton.translatesAutoresizingMaskIntoConstraints = false
        let globeCfg = UIImage.SymbolConfiguration(pointSize: 18, weight: .regular)
        compactGlobeButton.setImage(UIImage(systemName: "globe", withConfiguration: globeCfg), for: .normal)
        compactGlobeButton.accessibilityLabel = NSLocalizedString("Next keyboard", comment: "")
        compactGlobeButton.isHidden = true
        compactGlobeButton.addTarget(self, action: #selector(handleInputModeList(from:with:)), for: .allTouchEvents)
        topBar.addSubview(compactGlobeButton)

        // Signature Dictate Button (Black idle -> Red recording)
        dictateButton.translatesAutoresizingMaskIntoConstraints = false
        dictateButton.layer.cornerRadius = 14
        dictateButton.layer.cornerCurve = .continuous
        dictateButton.layer.shadowColor = UIColor.black.cgColor
        dictateButton.layer.shadowOffset = CGSize(width: 0, height: 2)
        dictateButton.layer.shadowRadius = 6
        dictateButton.layer.shadowOpacity = 0.18
        dictateButton.addTarget(self, action: #selector(handleDictateTap), for: .touchUpInside)
        dictateButton.addTarget(self, action: #selector(handleDictateDown), for: .touchDown)
        dictateButton.addTarget(self, action: #selector(handleDictateUp), for: [.touchUpOutside, .touchCancel, .touchDragExit])

        pulseLayer.translatesAutoresizingMaskIntoConstraints = false
        pulseLayer.isUserInteractionEnabled = false
        pulseLayer.layer.cornerRadius = 14
        pulseLayer.layer.cornerCurve = .continuous
        pulseLayer.backgroundColor = UIColor.white.withAlphaComponent(0.22)
        pulseLayer.alpha = 0
        dictateButton.addSubview(pulseLayer)

        micIcon.translatesAutoresizingMaskIntoConstraints = false
        micIcon.isUserInteractionEnabled = false
        micIcon.image = UIImage(systemName: "mic.fill", withConfiguration: UIImage.SymbolConfiguration(pointSize: 15, weight: .medium))
        micIcon.tintColor = UIColor(white: 0.96, alpha: 0.92)
        dictateButton.addSubview(micIcon)

        hintLabel.translatesAutoresizingMaskIntoConstraints = false
        hintLabel.isUserInteractionEnabled = false
        hintLabel.font = UIFont.systemFont(ofSize: 12, weight: .medium)
        hintLabel.textColor = UIColor(white: 0.95, alpha: 0.92)
        hintLabel.textAlignment = .center
        hintLabel.numberOfLines = 1
        hintLabel.adjustsFontSizeToFitWidth = true
        hintLabel.minimumScaleFactor = 0.78
        hintLabel.alpha = 0
        dictateButton.addSubview(hintLabel)

        topBar.addSubview(dictateButton)

        // Compact / Full Mode Toggle (right side)
        modeToggleButton.translatesAutoresizingMaskIntoConstraints = false
        let toggleCfg = UIImage.SymbolConfiguration(pointSize: 15, weight: .medium)
        modeToggleButton.setImage(UIImage(systemName: "chevron.down", withConfiguration: toggleCfg), for: .normal)
        modeToggleButton.accessibilityLabel = NSLocalizedString("Compact mode", comment: "")
        modeToggleButton.addTarget(self, action: #selector(handleModeToggle), for: .touchUpInside)
        topBar.addSubview(modeToggleButton)

        // Full Keyboard Stack
        keysStack.translatesAutoresizingMaskIntoConstraints = false
        keysStack.axis = .vertical
        keysStack.distribution = .fillEqually
        keysStack.spacing = 8
        view.addSubview(keysStack)

        let keysBottom = keysStack.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -6)
        self.keysBottom = keysBottom
        NSLayoutConstraint.activate([
            topBar.topAnchor.constraint(equalTo: view.topAnchor, constant: 8),
            topBar.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 8),
            topBar.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -8),
            topBar.heightAnchor.constraint(equalToConstant: 48),

            langButton.leadingAnchor.constraint(equalTo: topBar.leadingAnchor, constant: 2),
            langButton.centerYAnchor.constraint(equalTo: topBar.centerYAnchor),
            langButton.widthAnchor.constraint(equalToConstant: 44),
            langButton.heightAnchor.constraint(equalToConstant: 38),

            compactGlobeButton.leadingAnchor.constraint(equalTo: topBar.leadingAnchor, constant: 2),
            compactGlobeButton.centerYAnchor.constraint(equalTo: topBar.centerYAnchor),
            compactGlobeButton.widthAnchor.constraint(equalToConstant: 44),
            compactGlobeButton.heightAnchor.constraint(equalToConstant: 44),

            modeToggleButton.trailingAnchor.constraint(equalTo: topBar.trailingAnchor, constant: -4),
            modeToggleButton.centerYAnchor.constraint(equalTo: topBar.centerYAnchor),
            modeToggleButton.widthAnchor.constraint(equalToConstant: 48),
            modeToggleButton.heightAnchor.constraint(equalToConstant: 44),

            dictateButton.leadingAnchor.constraint(equalTo: langButton.trailingAnchor, constant: 10),
            dictateButton.trailingAnchor.constraint(equalTo: modeToggleButton.leadingAnchor, constant: -10),
            dictateButton.topAnchor.constraint(equalTo: topBar.topAnchor, constant: 2),
            dictateButton.bottomAnchor.constraint(equalTo: topBar.bottomAnchor, constant: -2),

            pulseLayer.leadingAnchor.constraint(equalTo: dictateButton.leadingAnchor),
            pulseLayer.trailingAnchor.constraint(equalTo: dictateButton.trailingAnchor),
            pulseLayer.topAnchor.constraint(equalTo: dictateButton.topAnchor),
            pulseLayer.bottomAnchor.constraint(equalTo: dictateButton.bottomAnchor),

            micIcon.centerXAnchor.constraint(equalTo: dictateButton.centerXAnchor),
            micIcon.centerYAnchor.constraint(equalTo: dictateButton.centerYAnchor),

            hintLabel.leadingAnchor.constraint(equalTo: dictateButton.leadingAnchor, constant: 10),
            hintLabel.trailingAnchor.constraint(equalTo: dictateButton.trailingAnchor, constant: -10),
            hintLabel.centerYAnchor.constraint(equalTo: dictateButton.centerYAnchor),

            keysStack.topAnchor.constraint(equalTo: topBar.bottomAnchor, constant: 8),
            keysStack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 4),
            keysStack.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -4),
            keysBottom
        ])

        applyTheme()
        updateLangLabel()
    }

    private func applyTheme() {
        let isDark = traitCollection.userInterfaceStyle == .dark
        let subtleBg = isDark ? UIColor.white.withAlphaComponent(0.10) : UIColor.black.withAlphaComponent(0.06)
        let subtleFg = isDark ? UIColor.white.withAlphaComponent(0.75) : UIColor.black.withAlphaComponent(0.65)

        langButton.backgroundColor = subtleBg
        langButton.setTitleColor(subtleFg, for: .normal)
        modeToggleButton.tintColor = subtleFg
        compactGlobeButton.tintColor = subtleFg
    }

    private func updateLangLabel() {
        switch lastAlphaMode {
        case .en: langButton.setTitle("EN", for: .normal)
        case .ru: langButton.setTitle("RU", for: .normal)
        case .uk: langButton.setTitle("UK", for: .normal)
        case .numbers, .symbols: langButton.setTitle("EN", for: .normal)
        }
    }

    // MARK: - Full Keyboard Layout (EN / RU / UK / 123 — works without Full Access)

    private func rowsForCurrentLayout() -> [[String]] {
        switch layoutMode {
        case .en:
            return [
                ["q","w","e","r","t","y","u","i","o","p"],
                ["a","s","d","f","g","h","j","k","l"],
                ["SHIFT","z","x","c","v","b","n","m","DEL"]
            ]
        case .ru:
            return [
                ["й","ц","у","к","е","н","г","ш","щ","з","х","ъ"],
                ["ф","ы","в","а","п","р","о","л","д","ж","э","ё"],
                ["SHIFT","я","ч","с","м","и","т","ь","б","ю","DEL"]
            ]
        case .uk:
            return [
                ["й","ц","у","к","е","н","г","ш","щ","з","х","ґ"],
                ["ф","і","в","а","п","р","о","л","д","ж","є"],
                ["SHIFT","я","ч","с","м","и","т","ь","б","ю","ї","DEL"]
            ]
        case .numbers:
            return [
                ["1","2","3","4","5","6","7","8","9","0"],
                ["-","/",":",";","(",")","$","&","@","\""],
                ["SYM",".",",","?","!","'","—","DEL"]
            ]
        case .symbols:
            return [
                ["[","]","{","}","#","%","^","*","+","="],
                ["_","\\","|","~","<",">","€","₴","«","»"],
                ["SYM",".",",","?","!","'","…","DEL"]
            ]
        }
    }

    private func rebuildKeys() {
        keysStack.arrangedSubviews.forEach {
            keysStack.removeArrangedSubview($0)
            $0.removeFromSuperview()
        }

        let isDark = traitCollection.userInterfaceStyle == .dark
        let keyBg = isDark ? UIColor(white: 0.22, alpha: 1) : UIColor.white
        let modBg = isDark ? UIColor(white: 0.16, alpha: 1) : UIColor(white: 0.84, alpha: 1)
        let keyFg = isDark ? UIColor(white: 0.96, alpha: 1) : UIColor(white: 0.08, alpha: 1)

        let rows = rowsForCurrentLayout()
        for row in rows {
            let rowStack = UIStackView()
            rowStack.axis = .horizontal
            rowStack.spacing = 4
            rowStack.distribution = .fill

            // Letters are all the same width, modifiers a little wider.
            var firstChar: UIButton?
            for token in row {
                let btn = makeKeyButton(token: token, keyBg: keyBg, modBg: modBg, keyFg: keyFg)
                rowStack.addArrangedSubview(btn)
                guard !["SHIFT", "SYM", "DEL"].contains(token) else { continue }
                if let first = firstChar {
                    btn.widthAnchor.constraint(equalTo: first.widthAnchor).isActive = true
                } else {
                    firstChar = btn
                }
            }
            keysStack.addArrangedSubview(rowStack)
        }

        // Bottom system row: [123/АБВ] [🌐] [Space] [↵]
        let bottomRow = UIStackView()
        bottomRow.axis = .horizontal
        bottomRow.spacing = 5
        bottomRow.distribution = .fill

        let numBtn = makeSystemKey(title: isLetters ? "123" : "ABC", bg: modBg, fg: keyFg)
        numBtn.addTarget(self, action: #selector(handleToggleNumbers), for: .touchUpInside)

        let globeBtn = makeSystemKey(title: nil, bg: modBg, fg: keyFg)
        globeBtn.setImage(UIImage(systemName: "globe", withConfiguration: UIImage.SymbolConfiguration(pointSize: 16, weight: .regular)), for: .normal)
        globeBtn.tintColor = keyFg
        globeBtn.addTarget(self, action: #selector(handleInputModeList(from:with:)), for: .allTouchEvents)

        let spaceBtn = makeSystemKey(title: layoutMode == .ru ? "пробел" : (layoutMode == .uk ? "пробіл" : "space"), bg: keyBg, fg: keyFg)
        spaceBtn.titleLabel?.font = UIFont.systemFont(ofSize: 14, weight: .regular)
        spaceBtn.addTarget(self, action: #selector(handleSpaceKey), for: .touchUpInside)

        let returnBtn = makeSystemKey(title: nil, bg: modBg, fg: keyFg)
        returnBtn.setImage(UIImage(systemName: "return", withConfiguration: UIImage.SymbolConfiguration(pointSize: 15, weight: .medium)), for: .normal)
        returnBtn.tintColor = keyFg
        returnBtn.addTarget(self, action: #selector(handleReturnKey), for: .touchUpInside)

        bottomRow.addArrangedSubview(numBtn)
        bottomRow.addArrangedSubview(globeBtn)
        bottomRow.addArrangedSubview(spaceBtn)
        bottomRow.addArrangedSubview(returnBtn)

        NSLayoutConstraint.activate([
            numBtn.widthAnchor.constraint(equalToConstant: 52),
            globeBtn.widthAnchor.constraint(equalToConstant: 44),
            returnBtn.widthAnchor.constraint(equalToConstant: 64)
        ])

        keysStack.addArrangedSubview(bottomRow)
    }

    private func makeKeyButton(token: String, keyBg: UIColor, modBg: UIColor, keyFg: UIColor) -> UIButton {
        let btn = UIButton(type: .system)
        btn.layer.cornerRadius = 6
        btn.layer.cornerCurve = .continuous
        btn.layer.shadowColor = UIColor.black.cgColor
        btn.layer.shadowOffset = CGSize(width: 0, height: 1)
        btn.layer.shadowRadius = 0.5
        btn.layer.shadowOpacity = 0.16

        if token == "SHIFT" {
            btn.backgroundColor = isShifted ? keyBg : modBg
            btn.tintColor = keyFg
            let imgName = isShifted ? "shift.fill" : "shift"
            btn.setImage(UIImage(systemName: imgName, withConfiguration: UIImage.SymbolConfiguration(pointSize: 15, weight: .medium)), for: .normal)
            btn.addTarget(self, action: #selector(handleShiftKey), for: .touchUpInside)
            btn.widthAnchor.constraint(equalToConstant: layoutMode == .en ? 46 : 38).isActive = true
        } else if token == "SYM" {
            btn.backgroundColor = modBg
            btn.setTitle(layoutMode == .symbols ? "123" : "#+=", for: .normal)
            btn.setTitleColor(keyFg, for: .normal)
            btn.titleLabel?.font = UIFont.systemFont(ofSize: 14, weight: .medium)
            btn.addTarget(self, action: #selector(handleToggleSymbols), for: .touchUpInside)
            btn.widthAnchor.constraint(equalToConstant: 46).isActive = true
        } else if token == "DEL" {
            btn.backgroundColor = modBg
            btn.tintColor = keyFg
            btn.setImage(UIImage(systemName: "delete.left", withConfiguration: UIImage.SymbolConfiguration(pointSize: 15, weight: .medium)), for: .normal)
            btn.addTarget(self, action: #selector(handleDeleteDown), for: .touchDown)
            btn.addTarget(self, action: #selector(handleDeleteUp), for: [.touchUpInside, .touchUpOutside, .touchCancel])
            btn.widthAnchor.constraint(equalToConstant: isLetters && layoutMode != .en ? 38 : 46).isActive = true
        } else {
            let display = (isShifted && isLetters) ? token.uppercased() : token
            btn.backgroundColor = keyBg
            btn.setTitle(display, for: .normal)
            btn.setTitleColor(keyFg, for: .normal)
            btn.titleLabel?.font = UIFont.systemFont(ofSize: 20, weight: .regular)
            btn.addTarget(self, action: #selector(handleCharKey(_:)), for: .touchUpInside)
        }
        return btn
    }

    private func makeSystemKey(title: String?, bg: UIColor, fg: UIColor) -> UIButton {
        let btn = UIButton(type: .system)
        btn.backgroundColor = bg
        btn.setTitleColor(fg, for: .normal)
        btn.titleLabel?.font = UIFont.systemFont(ofSize: 14, weight: .medium)
        btn.layer.cornerRadius = 6
        btn.layer.cornerCurve = .continuous
        btn.layer.shadowColor = UIColor.black.cgColor
        btn.layer.shadowOffset = CGSize(width: 0, height: 1)
        btn.layer.shadowRadius = 0.5
        btn.layer.shadowOpacity = 0.16
        if let title = title { btn.setTitle(title, for: .normal) }
        return btn
    }

    // MARK: - Key Handlers

    @objc private func handleCharKey(_ sender: UIButton) {
        guard let ch = sender.title(for: .normal) else { return }
        impactLight.impactOccurred()
        textDocumentProxy.insertText(ch)
        if isShifted && isLetters {
            isShifted = false
            rebuildKeys()
        }
    }

    @objc private func handleShiftKey() {
        impactLight.impactOccurred()
        isShifted.toggle()
        rebuildKeys()
    }

    @objc private func handleDeleteDown() {
        impactLight.impactOccurred()
        textDocumentProxy.deleteBackward()
        stopDeleteRepeat()
        // Repeat only when the key is held: an ordinary tap can last longer than 0.11 s.
        deleteRepeatTimer = Timer.scheduledTimer(withTimeInterval: 0.45, repeats: false) { [weak self] _ in
            self?.deleteRepeatTimer = Timer.scheduledTimer(withTimeInterval: 0.09, repeats: true) { [weak self] _ in
                self?.textDocumentProxy.deleteBackward()
            }
        }
    }

    @objc private func handleDeleteUp() {
        stopDeleteRepeat()
    }

    private func stopDeleteRepeat() {
        deleteRepeatTimer?.invalidate()
        deleteRepeatTimer = nil
    }

    @objc private func handleSpaceKey() {
        impactLight.impactOccurred()
        textDocumentProxy.insertText(" ")
    }

    @objc private func handleReturnKey() {
        impactLight.impactOccurred()
        textDocumentProxy.insertText("\n")
        if isLetters {
            isShifted = true
            rebuildKeys()
        }
    }

    @objc private func handleToggleNumbers() {
        impactLight.impactOccurred()
        if !isLetters {
            layoutMode = lastAlphaMode
        } else {
            lastAlphaMode = layoutMode
            layoutMode = .numbers
        }
        rebuildKeys()
    }

    @objc private func handleToggleSymbols() {
        impactLight.impactOccurred()
        layoutMode = layoutMode == .symbols ? .numbers : .symbols
        rebuildKeys()
    }

    @objc private func handleLangSwitch() {
        impactLight.impactOccurred()
        switch lastAlphaMode {
        case .en: lastAlphaMode = .ru
        case .ru: lastAlphaMode = .uk
        case .uk, .numbers, .symbols: lastAlphaMode = .en
        }
        layoutMode = lastAlphaMode
        updateLangLabel()
        rebuildKeys()
    }

    @objc private func handleModeToggle() {
        impactLight.impactOccurred()
        isCompactMode.toggle()
        UserDefaults.standard.set(isCompactMode, forKey: "untype.compact")
        updateHeight()
    }

    // MARK: - Dictation Button (App Store 4.4.1 Compliant — no openURL!)

    @objc private func handleDictateDown() {
        impactLight.prepare()
        UIView.animate(withDuration: 0.08, delay: 0, options: [.allowUserInteraction, .curveEaseOut]) {
            self.dictateButton.transform = CGAffineTransform(scaleX: 0.97, y: 0.95)
        }
    }

    @objc private func handleDictateUp() {
        UIView.animate(withDuration: 0.15, delay: 0, usingSpringWithDamping: 0.72, initialSpringVelocity: 0.4, options: [.allowUserInteraction]) {
            self.dictateButton.transform = .identity
        }
    }

    @objc private func handleDictateTap() {
        handleDictateUp()
        impactMedium.impactOccurred()

        // Never call openURL from Keyboard Extension (Apple Guideline 4.4.1)
        if !hasFullAccess {
            showHint(NSLocalizedString("Turn on Full Access to dictate", comment: ""))
            return
        }

        if !UntypeShared.isBackgroundSessionAlive {
            showHint(NSLocalizedString("Open Un—Type and start a session", comment: ""))
            return
        }

        let phase = UntypeShared.phase
        switch phase {
        case "recording":
            UntypeShared.post(UntypeShared.Notify.cmdStop)
        case "processing":
            break
        default:
            UntypeShared.post(UntypeShared.Notify.cmdStart)
        }
    }

    private func showHint(_ text: String) {
        hintHideWorkItem?.cancel()
        hintLabel.text = text
        UIView.animate(withDuration: 0.16) {
            self.micIcon.alpha = 0
            self.hintLabel.alpha = 1
        }
        let work = DispatchWorkItem { [weak self] in
            UIView.animate(withDuration: 0.22) {
                self?.hintLabel.alpha = 0
                self?.micIcon.alpha = 1
            }
        }
        hintHideWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.6, execute: work)
    }

    // MARK: - State & Darwin Sync

    private func startPollTimer() {
        pollTimer?.invalidate()
        pollTimer = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: true) { [weak self] _ in
            self?.refreshDictationState()
            self?.consumeTranscribedTextIfNeeded()      // in case a notification came before the text was readable
        }
    }

    private func refreshDictationState() {
        let alive = hasFullAccess && UntypeShared.isBackgroundSessionAlive
        let phase = alive ? UntypeShared.phase : "idle"
        let isDark = traitCollection.userInterfaceStyle == .dark

        dictateButton.layer.removeAnimation(forKey: "processingPulse")

        let targetColor: UIColor
        let borderColor: UIColor

        if !alive {
            targetColor = isDark
                ? UIColor(red: 0.16, green: 0.16, blue: 0.17, alpha: 1)
                : UIColor(red: 0.18, green: 0.18, blue: 0.19, alpha: 1)
            borderColor = isDark ? UIColor.white.withAlphaComponent(0.14) : UIColor.black.withAlphaComponent(0.10)
            micIcon.tintColor = UIColor(white: 0.92, alpha: 0.50)
            pulseLayer.alpha = 0
        } else {
            micIcon.tintColor = UIColor(white: 0.98, alpha: 0.95)
            switch phase {
            case "recording":
                targetColor = UIColor(red: 0.90, green: 0.22, blue: 0.20, alpha: 1)
                borderColor = UIColor.white.withAlphaComponent(0.18)
            case "processing":
                targetColor = UIColor(red: 0.08, green: 0.08, blue: 0.09, alpha: 1)
                borderColor = UIColor.white.withAlphaComponent(0.12)
                pulseLayer.alpha = 0
                startProcessingPulse()
            default:
                targetColor = UIColor(red: 0.07, green: 0.07, blue: 0.08, alpha: 1)
                borderColor = isDark ? UIColor.white.withAlphaComponent(0.14) : UIColor.white.withAlphaComponent(0.06)
                pulseLayer.alpha = 0
            }
        }

        UIView.animate(withDuration: 0.16, delay: 0, options: [.allowUserInteraction, .curveEaseOut]) {
            self.dictateButton.backgroundColor = targetColor
            self.dictateButton.layer.borderWidth = 0.5
            self.dictateButton.layer.borderColor = borderColor.cgColor
        }
    }

    private func startProcessingPulse() {
        let anim = CABasicAnimation(keyPath: "opacity")
        anim.fromValue = 1.0
        anim.toValue = 0.62
        anim.duration = 0.55
        anim.autoreverses = true
        anim.repeatCount = .infinity
        anim.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        dictateButton.layer.add(anim, forKey: "processingPulse")
    }

    private func updateVoiceLevel() {
        guard hasFullAccess && UntypeShared.phase == "recording" else {
            pulseLayer.alpha = 0
            return
        }
        let lvl = CGFloat(UntypeShared.defaults.float(forKey: UntypeShared.Key.lastLevel))
        let clamped = min(1.0, max(0.0, lvl))
        UIView.animate(withDuration: 0.08) {
            self.pulseLayer.alpha = clamped * 0.65
        }
    }

    private func consumeTranscribedTextIfNeeded() {
        // An old hidden copy of the keyboard also gets the notification: it must not take the text.
        guard hasFullAccess, isOnScreen else { return }
        // While dictation is still going, everything belongs here (the phone may have been locked meanwhile); later only fresh text.
        let isLive = ["recording", "processing"].contains(UntypeShared.phase)
        let chunks = UntypeShared.drainPendingChunks(maxAgeSec: isLive ? .infinity : 15)
        guard !chunks.isEmpty else { return }

        for chunk in chunks {
            if consumedChunkIDs.contains(chunk.id) { continue }
            consumedChunkIDs.insert(chunk.id)
            if consumedChunkIDs.count > 100 {
                consumedChunkIDs.removeAll()
                consumedChunkIDs.insert(chunk.id)
            }

            var output = chunk.text
            if let before = textDocumentProxy.documentContextBeforeInput,
               let lastChar = before.last,
               !lastChar.isWhitespace && !lastChar.isNewline {
                output = " " + output
            }
            textDocumentProxy.insertText(output)
        }
    }

    private func registerDarwinObservers() {
        guard !observersRegistered else { return }
        observersRegistered = true

        let center = CFNotificationCenterGetDarwinNotifyCenter()
        let selfPtr = Unmanaged.passUnretained(self).toOpaque()

        let cb: CFNotificationCallback = { _, observer, name, _, _ in
            guard let observer = observer, let name = name?.rawValue as String? else { return }
            let vc = Unmanaged<KeyboardViewController>.fromOpaque(observer).takeUnretainedValue()
            DispatchQueue.main.async {
                switch name {
                case String(UntypeShared.Notify.evtState):
                    vc.refreshDictationState()
                case String(UntypeShared.Notify.evtText):
                    vc.consumeTranscribedTextIfNeeded()
                case String(UntypeShared.Notify.evtLevel):
                    vc.updateVoiceLevel()
                default:
                    break
                }
            }
        }

        CFNotificationCenterAddObserver(center, selfPtr, cb, UntypeShared.Notify.evtState, nil, .deliverImmediately)
        CFNotificationCenterAddObserver(center, selfPtr, cb, UntypeShared.Notify.evtText, nil, .deliverImmediately)
        CFNotificationCenterAddObserver(center, selfPtr, cb, UntypeShared.Notify.evtLevel, nil, .deliverImmediately)
    }
}
