#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

if command -v mise >/dev/null 2>&1; then
  eval "$(mise env -s bash)"
fi

CLI_BIN="$ROOT_DIR/apps/cli/build/tidyflow"
mkdir -p "$ROOT_DIR/apps/cli/build"
dart compile exe "$ROOT_DIR/apps/cli/bin/tidyflow.dart" -o "$CLI_BIN"

SB="/tmp/tidyflow_sandbox/phase2_cli"
DD="/tmp/tidyflow_sandbox/phase2_data"
CFG="/tmp/tidyflow_sandbox/phase2_cfg/rules.yaml"
rm -rf "$SB" "$DD" "$(dirname "$CFG")"
mkdir -p "$SB" "$DD"

# 1. Initialize default rules.yaml
"$CLI_BIN" init --config "$CFG"
test -f "$CFG"

# 2. Populate mixed files
printf 'sample pdf content' > "$SB/report.pdf"
printf 'png image bytes' > "$SB/photo.png"
printf 'zip archive bytes' > "$SB/bundle.zip"
printf 'partial download' > "$SB/movie.crdownload"
printf 'hidden secret' > "$SB/.secret"
printf 'duplicate-content-payload' > "$SB/alpha_notes.txt"
printf 'duplicate-content-payload' > "$SB/beta_notes.txt"
printf 'vague doc content' > "$SB/document(1).pdf"

OLD_DATE="202612011200"
for f in "$SB/report.pdf" "$SB/photo.png" "$SB/bundle.zip" "$SB/movie.crdownload" "$SB/.secret" "$SB/alpha_notes.txt" "$SB/beta_notes.txt" "$SB/document(1).pdf"; do
  touch -t "$OLD_DATE" "$f"
done

INITIAL_SNAPSHOT="$(find "$SB" -maxdepth 3 | sort)"

echo "=== 1. scan --dry-run ==="
"$CLI_BIN" scan "$SB" --dry-run --config "$CFG" --data-dir "$DD"

AFTER_DRY_RUN="$(find "$SB" -maxdepth 3 | sort)"
test "$INITIAL_SNAPSHOT" = "$AFTER_DRY_RUN"
echo "Verified: scan --dry-run moved 0 files."

echo "=== 2. scan (execute) ==="
"$CLI_BIN" scan "$SB" --config "$CFG" --data-dir "$DD" --no-notify

test -f "$SB/Documents/report.pdf"
test -f "$SB/Documents/document(1).pdf"
test -f "$SB/Documents/alpha_notes.txt"
test -f "$SB/Duplicates/beta_notes.txt"
test -f "$SB/Images/photo.png"
test -f "$SB/Archives/bundle.zip"
test -f "$SB/movie.crdownload"
test -f "$SB/.secret"
echo "Verified: folder structure, Duplicates/, and SafetyGuard skips."

echo "=== 3. undo --list & undo ==="
"$CLI_BIN" undo --list --data-dir "$DD"
"$CLI_BIN" undo --data-dir "$DD"

AFTER_UNDO="$(find "$SB" -maxdepth 3 | sort)"
test "$INITIAL_SNAPSHOT" = "$AFTER_UNDO"
echo "Verified: undo restored exact initial directory state."

rm -rf /tmp/tidyflow_sandbox
