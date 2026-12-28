# un—type

Minimalist, 100% offline voice-to-text for macOS (Apple Silicon) and mobile web (PWA).
Hold a key, speak, release — text is pasted right where your cursor is. Zero cloud, zero telemetry, ~41 MB total.

- **Download macOS (Apple Silicon, macOS 14+):** [`Untype-3.0.0-arm64.dmg`](https://dev.maxshirko.me/un-type/Untype-3.0.0-arm64.dmg)
- **Mobile Web / PWA (iPhone & Android):** [`dev.maxshirko.me/un-type/`](https://dev.maxshirko.me/un-type/)

## Features

- **100% Offline & Fast:** Native Swift C-bridge to [TinyASR](https://github.com/dkaraush/tinyasr) (`en-ru-uk` + automatic language detection + Silero VAD + paragraph formatting). Loads in ~100 ms, zero Python or background servers.
- **2+ Hour Dictations:** Continuous background chunking on quiet pauses keeps RAM flat.
- **Swiss Editorial Caret UI:** Automatic Light & Dark themes, automatic UI language (`EN`, `RU`, `UK`), customizable shortcut (defaults to `Right Option`), analog VU-meter, 30-item local history, custom dictionary.
- **Signed Update Checks:** Periodic Ed25519-verified update checks with SHA-256 DMG verification.

## First Launch (Unsigned Build)

Untype is distributed free and open-source without an Apple Developer ID signature. On first launch:

1. Drag **Untype.app** to **Applications** and open it.
2. If macOS blocks the launch, open **System Settings → Privacy & Security**, scroll down, and click **Open Anyway**.
3. Grant **Microphone** and **Accessibility** permissions in the setup window.

## Building from Source

Requires macOS 14+ (Apple Silicon) and Xcode Command Line Tools (`swift`).
Place `libtinyasr.dylib` and TinyASR models (`en-ru-uk.tzf`, `silero_vad.onnx`, `tinylid.bin`, `tinypar.tpar`) in `~/Library/Application Support/Untype/tinyasr/`, then run:

```bash
bash build_app.sh /Applications/Untype.app
# or build a compressed DMG:
bash build_dmg.sh
```

## License & Credits

- **License:** [GNU General Public License v3.0](LICENSE)
- **Speech Engine:** [TinyASR](https://github.com/dkaraush/tinyasr) by Dmytro Karaush (GPL-3.0)
- **Typography:** [Inter](https://rsms.me/inter/) (SIL Open Font License 1.1)
- **Design & Product:** [Max Shirko](https://maxshirko.com)
