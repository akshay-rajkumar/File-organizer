# TidyFlow — Smart Cross-Platform File Organizer (Phase 1: Linux)

Local-first, safe file organizer built with a hexagonal architecture in pure Dart + Linux OS adapters + CLI + Flutter Linux Desktop GUI.

## Monorepo Structure

```text
tidyflow/
├── packages/
│   ├── tidyflow_core/     # Pure Dart engine, models, ports (zero UI/OS imports)
│   └── tidyflow_linux/    # Linux POSIX, XDG, notify-send, pdftotext adapters
├── apps/
│   ├── cli/               # Standalone `tidyflow` CLI
│   └── desktop/           # Flutter Linux Desktop GUI
└── config/
    └── default_rules.yaml # Default category & keyword rules
```

## Safety Guarantees

- **Dry-run first (`Planner`)**: Never mutates the filesystem while planning.
- **SafetyGuard**: Skips hidden files, symlinks, partial browser downloads (`.crdownload`, `.part`, `.tmp`, `.download`, `.opdownload`), and recently modified files (`min_file_age_seconds`).
- **Zero-deletion duplicate handling (`DuplicateDetector`)**: Groups by size first, computes SHA-256 only on size matches or collisions, routes exact duplicates to `Duplicates/`, and resolves different-content name collisions as `name (1).ext`.
- **Reversible batches (`HistoryStore`)**: Persists every batch in `$XDG_DATA_HOME/tidyflow/history/` for one-click or CLI `undo`.

## CLI Usage

```bash
# Preview plan (dry-run)
dart run apps/cli/bin/tidyflow.dart plan --dir /tmp/tidyflow_sandbox

# Execute organization
dart run apps/cli/bin/tidyflow.dart run --dir /tmp/tidyflow_sandbox --yes

# Watch directory continuously
dart run apps/cli/bin/tidyflow.dart watch --dir /tmp/tidyflow_sandbox

# View history & undo last batch
dart run apps/cli/bin/tidyflow.dart history
dart run apps/cli/bin/tidyflow.dart undo
```
