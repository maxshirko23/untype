# Un—Type iOS — сборка и подпись Ad Hoc (.ipa на 1 год)

Эта инструкция для сборки персонального `Untype.ipa` (приложение + 1-кнопочная клавиатура `Un—Type`) с подписью **Ad Hoc** под iPhone Макса. Подписанный Ad Hoc `.ipa` ставится по ссылке с сервера Макса (`https://dev.maxshirko.me/un-type/ios/`) и работает **1 год без переустановки**.

## 1. Подготовка (1 раз)

Нужны Xcode (15+), Rust (`rustup`) и XcodeGen:

```bash
brew install xcodegen
```

## 2. Собрать `libtinyasr.a`, подтянуть модели и сгенерировать проект

```bash
cd ios
chmod +x build_ios_lib.sh
./build_ios_lib.sh
open Untype.xcodeproj
```

Скрипт сам:
- соберёт статическую библиотеку `Vendor/libtinyasr.a` под `aarch64-apple-ios`;
- скачает 4 офлайн-модели (`en-ru-uk.tzf`, `silero_vad.onnx`, `tinylid.bin`, `tinypar.tpar`) в `Models/`;
- сгенерирует `Untype.xcodeproj`.

## 3. Добавить iPhone Макса (UDID) в Apple Developer

1. Зайди на [developer.apple.com/account/resources/devices](https://developer.apple.com/account/resources/devices/list).
2. Нажми **+** и добавь **UDID** iPhone Макса (Макс пришлёт его).

## 4. Настроить подпись в Xcode

В `Untype.xcodeproj` для **обоих** таргетов (`Untype` и `UntypeKeyboard`):
1. Вкладка **Signing & Capabilities** → выбери свой **Team**.
2. Убедись, что включён capability **App Groups** с одной и той же группой:
   - `group.me.maxshirko.untype` (если Apple попросит уникальный префикс — поменяй его в `project.yml`, `Untype.entitlements`, `UntypeKeyboard.entitlements` и `Shared/SharedBridge.swift` в `appGroupID`).
3. Если Bundle ID занят — поменяй префикс `me.maxshirko` в `project.yml` и в `manifest.plist` на сервере (главное, чтобы клавиатура имела `<app-bundle-id>.keyboard`).

## 5. Экспорт Ad Hoc `.ipa`

1. В верхнем меню Xcode выбери устройство **Any iOS Device (arm64)**.
2. **Product → Archive**.
3. В окне **Organizer** нажми **Distribute App** → **Custom** → **Release Testing (Ad Hoc)** → **Automatically manage signing** → **Export**.
4. Из экспортированной папки пришли Максу файл **`Untype.ipa`**.

Готово! Макс положит `Untype.ipa` на сервер и установит приложение на iPhone в один тап по ссылке `https://dev.maxshirko.me/un-type/ios/`.
