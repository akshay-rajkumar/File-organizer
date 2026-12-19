# TidyFlow — Smart Cross-Platform File Organizer (Phase 1: Linux)

Local-first, safe file organizer built with a hexagonal architecture in pure Dart + Linux OS adapters + CLI + Flutter Linux Desktop GUI (`liquid_glass_widgets`).

## Monorepo Structure

```text
tidyflow/
├── packages/
│   ├── tidyflow_core/     # Pure Dart engine, models, ports (zero UI/OS imports)
│   └── tidyflow_linux/    # Linux POSIX, XDG, notify-send, pdftotext adapters
├── apps/
│   ├── cli/               # Standalone `tidyflow` CLI
│   └── desktop/           # Flutter Linux Desktop GUI
├── config/
│   └── default_rules.yaml # Default category & keyword rules
└── scripts/
    ├── build_linux_desktop.sh
    └── verify_cli_sandbox.sh
```

## Safety Guarantees

- **Dry-run first (`Planner`)**: Never mutates the filesystem while planning.
- **SafetyGuard**: Skips hidden files, symlinks, partial browser downloads (`.crdownload`, `.part`, `.tmp`, `.download`, `.opdownload`), and recently modified files (`min_file_age_seconds`).
- **Zero-deletion duplicate handling (`DuplicateDetector`)**: Groups by size first, computes SHA-256 only on size matches or collisions, routes exact duplicates to `Duplicates/`, and resolves different-content name collisions as `name (1).ext`.
- **Reversible batches (`HistoryStore`)**: Persists every batch in `$XDG_DATA_HOME/tidyflow/history/` for one-click or CLI `undo`.

## Prerequisites

- **Dart & Flutter SDK** (configured via `mise.toml`; run `mise install` inside the repo root if needed)
- **Linux desktop build deps**: `cmake`, `ninja`, `clang` (or `mise`-managed `clang`), `gtk3`
- **Optional integrations**:
  - `pdftotext` (`poppler`) for first-page PDF snippet extraction when Local AI is enabled
  - `notify-send` (`libnotify`) for desktop completion notifications
  - [Ollama](https://ollama.com) (`ollama serve`, default `http://localhost:11434`, model `qwen3:1.7b`) for Tier 3 AI fallback

## Running the Desktop GUI

### 1. Build & Launch the Release Binary (Recommended)

```bash
cd /home/zoro/Projects/tidyflow
./scripts/build_linux_desktop.sh release
./apps/desktop/build/linux/x64/release/bundle/tidyflow_desktop
```

Optional shortcut to launch from anywhere as `tidyflow-gui`:

```bash
mkdir -p ~/.local/bin
ln -sf /home/zoro/Projects/tidyflow/apps/desktop/build/linux/x64/release/bundle/tidyflow_desktop ~/.local/bin/tidyflow-gui
```

### 2. Run in Development Mode (`flutter run`)

```bash
cd /home/zoro/Projects/tidyflow/apps/desktop
flutter pub get
flutter run -d linux
```

## Running the CLI

Run directly with Dart:

```bash
cd /home/zoro/Projects/tidyflow

# Create default ~/.config/tidyflow/rules.yaml
dart run apps/cli/bin/tidyflow.dart init

# Preview plan (dry-run, no files moved)
dart run apps/cli/bin/tidyflow.dart scan /tmp/tidyflow_sandbox --dry-run

# Execute organization (with optional Local AI fallback)
dart run apps/cli/bin/tidyflow.dart scan /tmp/tidyflow_sandbox
dart run apps/cli/bin/tidyflow.dart scan /tmp/tidyflow_sandbox --ai --model qwen3:1.7b

# View batch history & undo last batch
dart run apps/cli/bin/tidyflow.dart undo --list
dart run apps/cli/bin/tidyflow.dart undo
```

Or compile a standalone native CLI executable:

```bash
cd /home/zoro/Projects/tidyflow
mkdir -p apps/cli/build
dart compile exe apps/cli/bin/tidyflow.dart -o apps/cli/build/tidyflow
./apps/cli/build/tidyflow scan /tmp/tidyflow_sandbox --dry-run
```

## Running Tests & Sandbox Verification

```bash
cd /home/zoro/Projects/tidyflow

# Core, Linux adapter, and CLI tests
(cd packages/tidyflow_core && dart analyze && dart test)
(cd packages/tidyflow_linux && dart analyze && dart test)
(cd apps/cli && dart analyze && dart test)

# Desktop widget tests & analyzer
(cd apps/desktop && flutter analyze && flutter test)

# End-to-end CLI verification inside /tmp/tidyflow_sandbox
./scripts/verify_cli_sandbox.sh
```
