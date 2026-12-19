#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

if command -v mise >/dev/null 2>&1; then
  eval "$(mise env -s bash)"
fi

if ! command -v clang++ >/dev/null 2>&1; then
  CLANG_BIN_DIR="$(dirname "$(command -v clang-22 || true)")"
  if [[ -z "$CLANG_BIN_DIR" || ! -x "$CLANG_BIN_DIR/clang-22" ]]; then
    echo "Error: neither system clang++ nor mise clang-22 found." >&2
    exit 1
  fi
  SHIM_DIR="$(mktemp -d /tmp/tidyflow_clang_shim.XXXXXX)"
  trap 'rm -rf "$SHIM_DIR"' EXIT

  write_shim() {
    local target_bin="$1"
    local shim_path="$2"
    cat > "$shim_path" <<EOF
#!/usr/bin/env bash
is_compile=0
for arg in "\$@"; do
  case "\$arg" in
    -c|-E|-S|-M|-MM) is_compile=1; break ;;
  esac
done
if [[ "\$is_compile" -eq 1 ]]; then
  exec "$target_bin" --target=x86_64-pc-linux-gnu --gcc-toolchain=/usr "\$@"
else
  exec "$target_bin" --target=x86_64-pc-linux-gnu --gcc-toolchain=/usr -fuse-ld=/usr/bin/ld -L/usr/lib "\$@"
fi
EOF
    chmod +x "$shim_path"
  }

  write_shim "$CLANG_BIN_DIR/clang-22" "$SHIM_DIR/clang"
  write_shim "$CLANG_BIN_DIR/clang++-22" "$SHIM_DIR/clang++"
  export PATH="$SHIM_DIR:$PATH"
  rm -rf "$ROOT_DIR/apps/desktop/build/linux"
fi

MODE="${1:-release}"
cd "$ROOT_DIR/apps/desktop"
flutter build linux "--$MODE" --suppress-analytics
