#!/usr/bin/env bash
# build.sh — the module, the UI bundle, and a manifest with their hashes.
#
#   ./scripts/build.sh            # everything
#   ./scripts/build.sh --module   # module + manifest only
#
# The module is Nim compiled for wasm32 with clang; the shim and the flags are
# the same as in the Notes plugin (plugin/README.md explains why).

set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

VERSION="$(python3 -c "import json; print(json.load(open('manifest.json'))['version'])")"
WASM_NAME="ens.wasm"
UI_NAME="ens-ui.tar.gz"
NIM_FLAGS=(
  c --os:standalone --cpu:wasm32 --noMain -d:release -d:useMalloc --mm:arc --threads:off
  --cc:clang
  --passC:"--target=wasm32-unknown-unknown -nostdlibinc -fno-builtin -I$ROOT/plugin/shim"
  --passL:"--target=wasm32-unknown-unknown -nostdlib -Wl,--no-entry -Wl,--export-memory"
  --passL:"-Wl,--export=ens_quote -Wl,--export=ens_register_request -Wl,--export=ens_request_status"
)

echo "=== ENS dApp $VERSION ==="

echo "[1/3] module (Nim -> wasm32)"
( cd plugin && nim "${NIM_FLAGS[@]}" --out:"$ROOT/dist/$WASM_NAME" ens.nim )
HASH="$(sha256sum "dist/$WASM_NAME" | cut -d' ' -f1)"
echo "  dist/$WASM_NAME ($(du -h "dist/$WASM_NAME" | cut -f1))"
echo "  sha256: $HASH"

UI_HASH=""
if [[ "${1:-}" != "--module" ]]; then
  echo "[2/3] ui"
  ( cd ui && pnpm install --silent && pnpm --silent build )
  rm -rf dist/ui
  cp -R ui/dist dist/ui
  rm -f "dist/$UI_NAME"
  tar -czf "dist/$UI_NAME" -C dist/ui .
  UI_HASH="$(sha256sum "dist/$UI_NAME" | cut -d' ' -f1)"
  echo "  dist/$UI_NAME ($(du -h "dist/$UI_NAME" | cut -f1)), sha256: $UI_HASH"
fi

echo "[3/3] manifest.json"
python3 - "$VERSION" "$HASH" "$UI_HASH" <<'PY'
import json, sys

version, digest, ui_hash = sys.argv[1:4]
path = 'manifest.json'
manifest = json.load(open(path, encoding='utf-8'))
manifest['version'] = version
base = f"https://github.com/magnus-redkin/stauri-dapp-ens/releases/download/v{version}"
manifest['wasm'][0]['url'] = f"{base}/ens.wasm"
manifest['wasm'][0]['hash'] = digest
if ui_hash:
    manifest['stauri']['ui']['url'] = f"{base}/ens-ui.tar.gz"
    manifest['stauri']['ui']['hash'] = ui_hash
json.dump(manifest, open(path, 'w', encoding='utf-8'), indent=2)
open(path, 'a', encoding='utf-8').write('\n')
print(f"  manifest.json updated for v{version}")
PY

cp manifest.json dist/ens-manifest.json
echo "=== done"
