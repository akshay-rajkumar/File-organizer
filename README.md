# Ordo / TidyFlow — Local-First File Organizer & Storage Cleaner

[![Release](https://img.shields.io/github/v/release/akshay-rajkumar/File-organizer?label=Android%20Release)](https://github.com/akshay-rajkumar/File-organizer/releases/tag/v1.0.0)
[![Platform](https://img.shields.io/badge/Platforms-Android%20%7C%20Linux%20Desktop%20%7C%20CLI-0A84FF)](https://github.com/akshay-rajkumar/File-organizer)
[![Privacy Policy](https://img.shields.io/badge/Privacy-Local--First%20%7C%20Zero%20Telemetry-10B981)](https://akshay-rajkumar.github.io/File-organizer/privacy-policy.html)

A local-first, privacy-focused file organizer and storage cleaner built on a shared hexagonal Dart core (**`tidyflow_core`**) powering:

* **Ordo (`apps/mobile`)** — Android app (`io.github.akshayrajkumar.ordo`, Android 8.0+ / API 26–36) featuring folder organization, a Play-Store-compliant Storage Cleaner, Undo History, optional BYOK AI sorting, and an iOS 27 Liquid Glass interface (`liquid_glass_widgets`).
* **TidyFlow Desktop (`apps/desktop`)** — Flutter Linux Desktop GUI with a native frosted sidebar, dry-run preview, batch undo history, and rules/AI settings.
* **TidyFlow CLI (`apps/cli`)** — Standalone Dart CLI (`tidyflow`) for rule-driven sorting, dry-run planning, and batch rollback.

> **Downloads:** Prebuilt signed Android APKs (`Ordo-v1.0.0.apk` + SHA-256 checksum) are available on [GitHub Releases](https://github.com/akshay-rajkumar/File-organizer/releases/tag/v1.0.0).  
> **Privacy Policy:** [https://akshay-rajkumar.github.io/File-organizer/privacy-policy.html](https://akshay-rajkumar.github.io/File-organizer/privacy-policy.html)

---

## Key Capabilities

### 1. Safe Folder Organization (`Planner` + `Executor`)
* **Dry-Run First:** Scans and constructs a full `ExecutionPlan` before touching any file on disk.
* **3-Tier Hybrid Classification:**
  1. **Keyword & Regex Priority Rules** (`RuleEngine`)
  2. **Extension Category Mapping** (`Documents`, `Images`, `Videos`, `Audio`, `Archives`, `Installers`, `Code`, or custom categories in `config/default_rules.yaml`)
  3. **Optional AI Fallback** (`AiClassifier`) for uncategorized or ambiguously named files (`qwen3:1.7b` via local Ollama, or BYOK Gemini, OpenAI, Groq, OpenRouter, or custom OpenAI-compatible HTTPS endpoints)
* **Zero-Deletion Duplicate Routing (`DuplicateDetector`):** Groups by byte size first and computes SHA-256 only on colliding sizes, routing exact duplicates to `Duplicates/` and numbering distinct-content filename collisions as `name (1).ext`.
* **Cold Archive & Full Undo (`HistoryStore`):** Optionally archives files older than `N` days into `Archive/YYYY-MM/` and logs every batch for one-click rollback and empty-directory cleanup.

### 2. Android Storage Cleaner (`packages/tidyflow_core/lib/cleaner/`)
* **Six Dedicated Scanners (Isolate-Backed):**
  * **Junk & Temp:** `.tmp`, `.temp`, `.log`, `.bak`, `.old`, `.dmp`, `.crdownload`, `.part`, and thumbnail caches.
  * **Obsolete APKs:** `.apk`, `.apks`, and `.xapk` installers across Downloads, Documents, and messenger folders.
  * **Empty Folders:** Deepest-first bottom-up detection (preserving standard top-level directories).
  * **Global SHA-256 Duplicates:** Two-stage hashing (partial 4 KB + full 64 KB streamed SHA-256), preserving the oldest copy by default.
  * **Large Files:** Configurable size thresholds (`25 MB`, `50 MB`, `100 MB`, `250 MB`).
  * **WhatsApp & Business Media:** Organized into Received/Sent Videos & Images, Documents, and Audio/Voice Notes.
* **Explicit Confirmation Only:** Every cleaner operation shows a read-only preview first and requires an explicit confirmation dialog clearly warning that permanent deletions cannot be undone.

---

## Security & Play Store Compliance Architecture

| Control | Implementation |
| :--- | :--- |
| **Protected Path Blocklist** | `SafetyGuard`, `CleanerGuard`, and `AndroidDirectFsAdapter` strictly exclude `/Android/data`, `/Android/obb`, `/Android/sandbox`, `.nomedia`, dotfiles, symlinks, active downloads, and files modified within the last 60 seconds. |
| **Hardware-Backed API Key Storage** | Cloud AI keys are stored exclusively in OS keystores (`FlutterSecureStorage` on Android with `migrateWithBackup: false`; Linux keyring on desktop; environment variables in CLI) and never saved in `rules.yaml` or logs. |
| **Strict Transport Security** | Android `network_security_config.xml` sets `cleartextTrafficPermitted="false"`, paired with pre-save and pre-request `https://` validation for cloud AI endpoints. |
| **Cloud Privacy Default** | `sendFileSnippetsToCloud` defaults to `false`—only filenames, extensions, and sizes are transmitted unless snippet sharing is explicitly opted in. |
| **Zero Cloud Backup / Leakage** | `android:allowBackup="false"`, plus `backup_rules.xml` and `data_extraction_rules.xml` excluding app files, shared prefs, databases, and external storage from backup and transfer. |
| **Zero Forbidden APIs** | No `QUERY_ALL_PACKAGES`, `PACKAGE_USAGE_STATS`, `CLEAR_APP_CACHE`, `DELETE_CACHE_FILES`, `AccessibilityService`, analytics SDKs, or ad frameworks. |
| **Release Binary Hardening** | R8 shrinking/obfuscation, Dart `--obfuscate --split-debug-info`, `extractNativeLibs="false"`, and verified 16 KB ELF/`zipalign` alignment (`minSdk 26`, `targetSdk 36`). |

---

## Monorepo Structure

```text
tidyflow/
├── packages/
│   ├── tidyflow_core/              # Pure Dart engine, cleaner scanners, models & ports (zero UI/OS imports)
│   ├── tidyflow_android/           # Android direct FS adapter, Kotlin permission/MediaStore bridge & KeyStore secret store
│   └── tidyflow_linux/             # Linux POSIX FS, XDG paths, notify-send & pdftotext adapters
├── apps/
│   ├── mobile/                     # Ordo Android app (Flutter, Material/Cupertino + Liquid Glass UI)
│   ├── desktop/                    # TidyFlow Linux Desktop GUI (Flutter)
│   └── cli/                        # Standalone Dart CLI (`tidyflow`)
├── config/
│   └── default_rules.yaml          # Default category extensions, regex rules & safety settings
├── docs/
│   ├── index.html                  # GitHub Pages landing page
│   └── privacy-policy.html         # Hosted HTTPS privacy policy
└── scripts/
    ├── build_linux_desktop.sh      # Linux desktop bundle builder
    └── verify_cli_sandbox.sh       # End-to-end sandbox verification inside /tmp/tidyflow_sandbox
```

---

## Prerequisites

* **Flutter & Dart SDK:** Managed via `mise.toml` (`flutter 3.50.3`, `java 21`, `ninja`, `clang`) — run `mise install` in the repository root if using `mise`.
* **Android Builds (`apps/mobile`):** Android SDK (`compileSdk 36`, `build-tools 36.0.0`).
* **Linux Desktop Builds (`apps/desktop`):** `cmake`, `ninja`, `clang`, and GTK 3 development headers.
* **Optional Linux Integrations:**
  * `pdftotext` (`poppler`) for first-page PDF snippets when AI sorting is enabled
  * `notify-send` (`libnotify`) for desktop notifications
  * [Ollama](https://ollama.com) (`http://localhost:11434`, default model `qwen3:1.7b`) for offline local AI sorting

---

## Quick Start

### 1. Android App (`Ordo` — `apps/mobile`)

#### Install Prebuilt APK
Download `Ordo-v1.0.0.apk` and `Ordo-v1.0.0.apk.sha256` from [GitHub Releases](https://github.com/akshay-rajkumar/File-organizer/releases/tag/v1.0.0) and verify integrity before installing:

```bash
sha256sum -c Ordo-v1.0.0.apk.sha256
```

Expected signing certificate SHA-256 fingerprint:
`fd42e7ed79088d8921ed149e9b5f9b5bb9d63c6455839997c785339d58336259`

#### Run & Build From Source

```bash
cd apps/mobile
flutter pub get

# Run in debug/profile mode on a connected device
flutter run
```

To build signed release artifacts (`APK` / `AAB`), configure `apps/mobile/android/key.properties` from the template (never commit `key.properties` or `.jks` files):

```bash
cp apps/mobile/android/key.properties.example apps/mobile/android/key.properties
# Edit apps/mobile/android/key.properties with your keystore path, alias, and passwords

cd apps/mobile
flutter build apk --release --obfuscate --split-debug-info=build/app/outputs/symbols
flutter build appbundle --release --obfuscate --split-debug-info=build/app/outputs/symbols
```

---

### 2. Linux Desktop GUI (`apps/desktop`)

#### Build & Launch Release Bundle

```bash
./scripts/build_linux_desktop.sh release
./apps/desktop/build/linux/x64/release/bundle/tidyflow_desktop
```

#### Development Mode

```bash
cd apps/desktop
flutter pub get
flutter run -d linux
```

---

### 3. CLI (`apps/cli`)

Run directly with Dart:

```bash
# Initialize default rules at ~/.config/tidyflow/rules.yaml
dart run apps/cli/bin/tidyflow.dart init

# Dry-run preview (never mutates files)
dart run apps/cli/bin/tidyflow.dart scan /tmp/tidyflow_sandbox --dry-run

# Execute organization (optionally with Local Ollama or Cloud BYOK AI)
dart run apps/cli/bin/tidyflow.dart scan /tmp/tidyflow_sandbox
dart run apps/cli/bin/tidyflow.dart scan /tmp/tidyflow_sandbox --ai --provider ollama --model qwen3:1.7b

# Cloud BYOK example (reads API key from TIDYFLOW_API_KEY or provider env var)
TIDYFLOW_API_KEY="your-key" dart run apps/cli/bin/tidyflow.dart scan /tmp/tidyflow_sandbox --ai --provider gemini

# View batch history and roll back the latest batch
dart run apps/cli/bin/tidyflow.dart undo --list
dart run apps/cli/bin/tidyflow.dart undo
```

Compile a standalone native binary:

```bash
mkdir -p apps/cli/build
dart compile exe apps/cli/bin/tidyflow.dart -o apps/cli/build/tidyflow
./apps/cli/build/tidyflow scan /tmp/tidyflow_sandbox --dry-run
```

---

## Testing & Verification

All automated verification uses isolated temp directories or `/tmp/tidyflow_sandbox` and never touches your personal `~/Downloads` folder:

```bash
# Pure Dart core, OS adapters, and CLI suites
(cd packages/tidyflow_core && dart analyze && dart test)
(cd packages/tidyflow_linux && dart analyze && dart test)
(cd packages/tidyflow_android && flutter analyze && flutter test)
(cd apps/cli && dart analyze && dart test)

# Flutter UI analyzer & widget tests
(cd apps/desktop && flutter analyze && flutter test)
(cd apps/mobile && flutter analyze && flutter test)

# End-to-end CLI sandbox integration test (creates, organizes, and undoes /tmp/tidyflow_sandbox)
./scripts/verify_cli_sandbox.sh
```

---

## Links & Contact

* **GitHub Repository:** [https://github.com/akshay-rajkumar/File-organizer](https://github.com/akshay-rajkumar/File-organizer)
* **Releases:** [https://github.com/akshay-rajkumar/File-organizer/releases](https://github.com/akshay-rajkumar/File-organizer/releases)
* **Privacy Policy:** [https://akshay-rajkumar.github.io/File-organizer/privacy-policy.html](https://akshay-rajkumar.github.io/File-organizer/privacy-policy.html)
* **Issues & Feedback:** [https://github.com/akshay-rajkumar/File-organizer/issues](https://github.com/akshay-rajkumar/File-organizer/issues)
