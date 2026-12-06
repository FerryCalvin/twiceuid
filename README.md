# TwiceUID

Cross-platform **Flutter** mobile application for reading, storing, and verifying **NFC / RFID** tags and NDEF records.

![Flutter](https://img.shields.io/badge/Flutter-02569B?style=flat-square&logo=flutter&logoColor=white)
![Dart](https://img.shields.io/badge/Dart-3.11-0175C2?style=flat-square&logo=dart&logoColor=white)
![License](https://img.shields.io/badge/License-MIT-blue?style=flat-square)

## Features

- **NFC Tag Scanning & NDEF Parsing**: Powered by `nfc_manager` and `ndef_record` to read and inspect tag payloads.
- **Local Tag Storage**: Saves scanned RFID/NFC tag profiles locally using `shared_preferences`.
- **Gate Verification Model**: Structured verification workflow (`gate_verification_model.dart`) for access-control testing.

## Project Structure

```text
lib/
├── main.dart
├── models/      # Gate verification, NDEF record, and RFID tag models
├── services/    # NFC hardware service & local tag storage
├── ui/          # Screens and reusable widgets
└── utils/
```

## Getting Started

```bash
git clone https://github.com/FerryCalvin/twiceuid.git
cd twiceuid
flutter pub get
flutter run
```

> **Note**: Testing NFC features requires a physical Android/iOS device with NFC hardware enabled.

## License

This project is licensed under the [MIT License](LICENSE).
