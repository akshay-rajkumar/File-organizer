# Ordo — Smart File Organizer & Storage Cleaner

[![Release](https://img.shields.io/github/v/release/akshay-rajkumar/File-organizer?label=Android%20Release)](https://github.com/akshay-rajkumar/File-organizer/releases/tag/v1.1.0)
[![Platform](https://img.shields.io/badge/Platforms-Android%20%7C%20Linux%20Desktop%20%7C%20CLI-0A84FF)](https://github.com/akshay-rajkumar/File-organizer)
[![Privacy Policy](https://img.shields.io/badge/Privacy-Local--First%20%7C%20Zero%20Telemetry-10B981)](https://akshay-rajkumar.github.io/File-organizer/privacy-policy.html)

**Ordo** keeps your phone and computer tidy without risking your files. It sorts cluttered folders like `Downloads`, finds duplicate and junk clutter taking up space, and lets you swipe through photos to decide what stays—all locally on your device with full preview and undo safety.

> **Download Android APK:** Prebuilt signed APKs (`Ordo-v1.1.0.apk` + SHA-256 checksum) are on [GitHub Releases](https://github.com/akshay-rajkumar/File-organizer/releases/tag/v1.1.0).  
> **Privacy Policy:** [https://akshay-rajkumar.github.io/File-organizer/privacy-policy.html](https://akshay-rajkumar.github.io/File-organizer/privacy-policy.html)

---

## Screenshots

| Organize (Preview Before Moving) | Clean (Grouped Storage Overview) | Rules & AI Settings |
| :---: | :---: | :---: |
| <img src="docs/screenshots/organize.png" alt="Ordo Organize tab showing dry-run file sorting preview" width="240" /> | <img src="docs/screenshots/clean.png" alt="Ordo Clean tab showing storage usage and grouped cleanup categories" width="240" /> | <img src="docs/screenshots/settings.png" alt="Ordo Rules & AI settings screen with Dark Mode and BYOK AI options" width="240" /> |

---

## How Ordo Works

Ordo is designed around four simple tabs plus a top-right Settings icon:

### 1. Organize — Sort Any Folder Safely
1. **Pick a folder** (such as `Downloads` or `Documents`).
2. Tap **Scan & Preview**. Ordo builds a preview list (`Documents/`, `Images/`, `Archives/`, `Duplicates/`, etc.) without moving a single file yet.
3. Uncheck anything you want to leave in place, inspect details, or tap **Apply Selected** to organize everything cleanly.
4. Optional **• AI** pill (top-right): lets Ordo smart-sort confusing filenames (like `scan_01.pdf`) using a local or user-supplied AI model.

### 2. Clean — Find & Remove Unwanted Clutter
Tap **Scan Storage** to see how much space is used and reclaimable, organized into four clear sections:
* **Quick Cleanup:**
  * **Junk & Empty Folders** — Temporary files, `.tmp`/`.log` leftovers, thumbnails, and empty folders.
  * **Large Files** — Heavy videos and files (`25 MB`–`250 MB` filterable threshold).
  * **Duplicate Files** — Exact byte-identical copies (keeps your oldest copy protected by default).
  * **WhatsApp & App Media** — Separate photo, video, audio, and document views for WhatsApp, Telegram, Instagram, Snapchat, and Downloads.
* **Photos & Media:**
  * **Screenshots** — Grouped by age (*Last 7 days*, *30–90 days*, *Older than 90 days*) with quick visual selection.
  * **Similar & Blurry Photos** — Finds burst duplicates (automatically protecting the sharpest **Best Shot**) and blurry camera photos.
  * **Compress Media** — Shrinks heavy photos and videos on-device without deleting your originals (`Save as Copy` by default).
* **Files & Installers:**
  * **APK Installers** — Downloaded `.apk` and `.apks` packages no longer needed after installation.
  * **Extracted Archives** — `.zip` and `.tar.gz` archives whose contents are already extracted into a matching folder.
* **System Utilities:**
  * **Review App Caches** — Opens Android's built-in Storage settings screen safely.

> **No silent deletions:** Every delete action asks for your confirmation first and reminds you when permanent deletion cannot be undone.

### 3. History — One-Tap Undo
Made a sorting change you want back? Open **History** to inspect every file move from past batches and tap **Undo** to restore files to their original folders.

### 4. Swipe — Fast Photo Triage
Browse photos by **Album** or **By Month**, then swipe **Right to Keep** or **Left to Stage for Trash**—with a **Rewind** button if you change your mind. Nothing leaves your phone until you open the Trash Queue and confirm.

### Top-Right Settings Icon
Tap the gear icon in the top-right corner of any tab to switch **Dark / Light Mode**, toggle **Reduce Transparency**, manage sorting rules, or configure optional **BYOK AI** providers (stored securely in Android KeyStore / Linux keyring).

---

## Also Available On Linux Desktop & Terminal

* **Ordo Desktop (`apps/desktop`):** Linux desktop GUI with a frosted navigation sidebar, dry-run folder organizer, Linux Storage Cleaner (junk, obsolete `.deb`/`.rpm`/`.AppImage` installers, SHA-256 duplicates, large files, thumbnails & Trash), and batch undo.
* **Ordo CLI (`apps/cli`):** Terminal tool (`ordo init`, `ordo scan --dry-run`, `ordo scan`, `ordo undo`) for keyboard-first workflows and scripts.

---
---

## Technical Architecture & Developer Reference

### Core Engine Design (`packages/ordo_core`)

Ordo uses a hexagonal (ports-and-adapters) architecture so pure-Dart business logic is shared cleanly across Android, Linux Desktop, and CLI:

* **3-Tier Hybrid Classification (`Planner` + `Executor`):**
  1. **Keyword & Regex Priority Rules** (`RuleEngine`)
  2. **Extension Category Mapping** (`config/default_rules.yaml`)
  3. **Optional AI Fallback** (`AiClassifier` supporting local Ollama `qwen3:1.7b` and OpenAI-compatible HTTPS BYOK providers: Gemini, OpenAI, Groq, OpenRouter, custom endpoints)
* **Zero-Deletion Duplicate Routing (`DuplicateDetector`):** Groups candidates by byte size first and computes SHA-256 only when sizes collide, routing exact copies to `Duplicates/` and numbering colliding distinct filenames (`name (1).ext`).
* **Isolate-Backed Cleaner Engine (`packages/ordo_core/lib/cleaner/`):**
  * Deduplicates symlinked/overlapping paths via `CleanerGuard.canonicalPathOf` so no file is double-counted across folders or buckets.
  * Keeps WhatsApp `Sent/`, `Private/`, `.Statuses`, `.Links`, `.Shared`, `.nomedia`, and `.trashed-*` separate from received media buckets.
  * Runs directory scans, two-stage partial/full SHA-256 duplicate hashing, archive comparison, `SwipePhotoScanner`, `PhotoQualityAnalyzer` (`dHash64` + Laplacian sharpness), and batch deletion inside background Dart isolates.

### Security & Play Store Compliance

| Control | Implementation |
| :--- | :--- |
| **Protected Path Blocklist** | `SafetyGuard`, `CleanerGuard`, and `AndroidDirectFsAdapter` exclude `/Android/data`, `/Android/obb`, `/Android/sandbox`, `.nomedia`, dotfiles, symlinks, active downloads, and files modified within the last 60 seconds. |
| **Hardware-Backed API Key Storage** | Cloud AI keys are stored exclusively in OS keystores (`FlutterSecureStorage` on Android with `migrateWithBackup: false`; Linux keyring on desktop; env vars in CLI) and never written to `rules.yaml` or logs. |
| **Strict Transport Security** | Android `network_security_config.xml` sets `cleartextTrafficPermitted="false"`, paired with pre-save and pre-request `https://` validation for cloud AI endpoints. |
| **Cloud Privacy Default** | `sendFileSnippetsToCloud` defaults to `false`—only filenames, extensions, and sizes are transmitted unless snippet sharing is explicitly enabled. |
| **Zero Cloud Backup / Leakage** | `android:allowBackup="false"`, plus `backup_rules.xml` and `data_extraction_rules.xml` excluding app files, prefs, databases, and external storage. |
| **Zero Forbidden APIs** | No `QUERY_ALL_PACKAGES`, `PACKAGE_USAGE_STATS`, `CLEAR_APP_CACHE`, `DELETE_CACHE_FILES`, `AccessibilityService`, analytics SDKs, or ad frameworks. |
| **Atomic Media Compression** | Image & video compression (`BitmapFactory`/`ExifInterface` + Jetpack Media3 `Transformer` `1.9.2`, zero FFmpeg `.so` bloat) writes to hidden `.ordo_tmp_*` files first, verifies smaller size, and defaults to `Save as Copy`. |
| **Release Binary Hardening** | R8 shrinking/obfuscation, Dart `--obfuscate --split-debug-info`, `extractNativeLibs="false"`, non-exported `FileProvider`, and 16 KB ELF/`zipalign` alignment (`minSdk 26`, `targetSdk 36`). |

---

### Monorepo Structure

```text
.
├── packages/
│   ├── ordo_core/                  # Pure Dart engine, cleaner & photo-quality analyzers, models & ports
│   ├── ordo_android/               # Android direct FS adapter, Kotlin MediaStore/FileProvider/Media3 bridge & KeyStore secret store
│   └── ordo_linux/                 # Linux POSIX FS, XDG paths, storage stats, notify-send & pdftotext adapters
├── apps/
│   ├── mobile/                     # Ordo Android app (Flutter, Material/Cupertino + Liquid Glass UI)
│   ├── desktop/                    # Ordo Linux Desktop GUI (Flutter)
│   └── cli/                        # Standalone Dart CLI (`ordo`)
├── config/
│   └── default_rules.yaml          # Default category extensions, regex rules & safety settings
├── docs/
│   ├── index.html                  # GitHub Pages landing page
│   ├── privacy-policy.html         # Hosted HTTPS privacy policy
│   └── screenshots/                # README screenshots
├── packaging/
│   └── ordo.desktop                # Linux Desktop entry file
└── scripts/
    ├── build_linux_desktop.sh      # Linux desktop bundle builder
    └── verify_cli_sandbox.sh       # End-to-end sandbox verification inside /tmp/ordo_sandbox
```

---

### Prerequisites

* **Flutter & Dart SDK:** Managed via `mise.toml` (`flutter 3.50.3`, `java 21`, `ninja`, `clang`) — run `mise install` in the repository root if using `mise`.
* **Android Builds (`apps/mobile`):** Android SDK (`compileSdk 36`, `build-tools 36.0.0`).
* **Linux Desktop Builds (`apps/desktop`):** `cmake`, `ninja`, `clang`, and GTK 3 development headers.
* **Optional Linux Integrations:**
  * `pdftotext` (`poppler`) for first-page PDF snippets when AI sorting is enabled
  * `notify-send` (`libnotify`) for desktop notifications
  * [Ollama](https://ollama.com) (`http://localhost:11434`, default model `qwen3:1.7b`) for offline local AI sorting

---

### Quick Start & Build Instructions

#### 1. Android App (`apps/mobile`)

**Install Prebuilt APK:**  
Download `Ordo-v1.1.0.apk` and `Ordo-v1.1.0.apk.sha256` from [GitHub Releases](https://github.com/akshay-rajkumar/File-organizer/releases/tag/v1.1.0) and verify integrity before installing:

```bash
sha256sum -c Ordo-v1.1.0.apk.sha256
```

Expected signing certificate SHA-256 fingerprint:  
`fd42e7ed79088d8921ed149e9b5f9b5bb9d63c6455839997c785339d58336259`

**Run & Build From Source:**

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

#### 2. Linux Desktop GUI (`apps/desktop`)

```bash
# Build & launch release bundle
./scripts/build_linux_desktop.sh release
./apps/desktop/build/linux/x64/release/bundle/ordo_desktop

# Or run in development mode
cd apps/desktop
flutter pub get
flutter run -d linux
```

#### 3. CLI (`apps/cli`)

```bash
# Initialize default rules at ~/.config/ordo/rules.yaml
dart run apps/cli/bin/ordo.dart init

# Dry-run preview (never mutates files)
dart run apps/cli/bin/ordo.dart scan /tmp/ordo_sandbox --dry-run

# Execute organization (optionally with Local Ollama or Cloud BYOK AI)
dart run apps/cli/bin/ordo.dart scan /tmp/ordo_sandbox
dart run apps/cli/bin/ordo.dart scan /tmp/ordo_sandbox --ai --provider ollama --model qwen3:1.7b

# Cloud BYOK example (reads API key from ORDO_API_KEY or provider env var)
ORDO_API_KEY="your-key" dart run apps/cli/bin/ordo.dart scan /tmp/ordo_sandbox --ai --provider gemini

# View batch history and roll back the latest batch
dart run apps/cli/bin/ordo.dart undo --list
dart run apps/cli/bin/ordo.dart undo

# Compile a standalone native binary
mkdir -p apps/cli/build
dart compile exe apps/cli/bin/ordo.dart -o apps/cli/build/ordo
./apps/cli/build/ordo scan /tmp/ordo_sandbox --dry-run
```

---

### Testing & Verification

All automated verification uses isolated temp directories or `/tmp/ordo_sandbox` and never touches personal `~/Downloads`:

```bash
# Pure Dart core, OS adapters, and CLI suites
(cd packages/ordo_core && dart analyze && dart test)
(cd packages/ordo_linux && dart analyze && dart test)
(cd packages/ordo_android && flutter analyze && flutter test)
(cd apps/cli && dart analyze && dart test)

# Flutter UI analyzer & widget tests
(cd apps/desktop && flutter analyze && flutter test)
(cd apps/mobile && flutter analyze && flutter test)

# End-to-end CLI sandbox integration test (creates, organizes, and undoes /tmp/ordo_sandbox)
./scripts/verify_cli_sandbox.sh
```

---

### Links & Contact

* **GitHub Repository:** [https://github.com/akshay-rajkumar/File-organizer](https://github.com/akshay-rajkumar/File-organizer)
* **Releases:** [https://github.com/akshay-rajkumar/File-organizer/releases](https://github.com/akshay-rajkumar/File-organizer/releases)
* **Privacy Policy:** [https://akshay-rajkumar.github.io/File-organizer/privacy-policy.html](https://akshay-rajkumar.github.io/File-organizer/privacy-policy.html)
* **Issues & Feedback:** [https://github.com/akshay-rajkumar/File-organizer/issues](https://github.com/akshay-rajkumar/File-organizer/issues)
