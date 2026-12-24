#!/bin/sh
# Verifies every built grammar symbol in libNibTreeSitterGrammars.a returns a non-NULL
# TSLanguage pointer with a compatible Tree-sitter ABI version.
# Usage:
#   sh Scripts/verify.sh [--filter=a,b] [--sanitize=address]
set -eu

ROOT_DIR="$(CDPATH='' cd -- "$(dirname -- "$0")/.." && pwd)"
MANIFEST="$ROOT_DIR/grammars.json"
BUILD_DIR="$ROOT_DIR/.build"
STAGE_DIR="$BUILD_DIR/stage"
LIB_PATH="$STAGE_DIR/libNibTreeSitterGrammars.a"
HEADER_DIR="$STAGE_DIR/Headers"
VERIFY_C="$BUILD_DIR/verify_grammars.c"
VERIFY_BIN="$BUILD_DIR/verify_grammars"

FILTER=""
SANITIZE=""

for arg in "$@"; do
  case "$arg" in
    --filter=*)
      FILTER="${arg#*=}"
      ;;
    --sanitize=address)
      SANITIZE="-fsanitize=address -fno-omit-frame-pointer"
      ;;
    -h | --help)
      echo "Usage: sh Scripts/verify.sh [--filter=a,b] [--sanitize=address]"
      exit 0
      ;;
    *)
      echo "Unknown option: $arg" >&2
      exit 2
      ;;
  esac
done

if [ ! -f "$LIB_PATH" ]; then
  echo "Error: $LIB_PATH not found. Run 'sh Scripts/build.sh' first." >&2
  exit 1
fi

SDK_PATH="$(xcrun --sdk macosx --show-sdk-path)"
MACOS_MIN="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["macos_min_version"])' "$MANIFEST")"
CC="$(xcrun --find clang)"

python3 - "$MANIFEST" "$FILTER" >"$VERIFY_C" <<'PY'
import json, sys

data = json.load(open(sys.argv[1]))
min_abi = data["min_abi_version"]
max_abi = data["max_abi_version"]
filt = set(x.strip() for x in sys.argv[2].split(",") if x.strip()) if sys.argv[2] else None
grammars = [g for g in data["grammars"] if filt is None or g["name"] in filt]

print('#include <stdint.h>')
print('#include <stdio.h>')
print('#include "NibTreeSitterGrammars.h"')
print('')
print('struct TSLanguageHeader { uint32_t abi_version; };')
print('')
print('int main(void) {')
print('    int failures = 0;')
print(f'    const uint32_t min_abi = {min_abi}u;')
print(f'    const uint32_t max_abi = {max_abi}u;')
for g in grammars:
    sym = g["symbol"]
    name = g["name"]
    print(f'    {{')
    print(f'        const struct TSLanguageHeader *lang = (const struct TSLanguageHeader *){sym}();')
    print(f'        if (!lang) {{')
    print(f'            fprintf(stderr, "FAIL: {name} ({sym}) returned NULL\\n");')
    print(f'            failures++;')
    print(f'        }} else if (lang->abi_version < min_abi || lang->abi_version > max_abi) {{')
    print(f'            fprintf(stderr, "FAIL: {name} ({sym}) ABI %u outside [%u, %u]\\n", lang->abi_version, min_abi, max_abi);')
    print(f'            failures++;')
    print(f'        }}')
    print(f'    }}')
print('    if (failures > 0) {')
print('        fprintf(stderr, "%d grammar verification failure(s).\\n", failures);')
print('        return 1;')
print('    }')
print(f'    printf("Verified {len(grammars)} grammars (ABI %u..%u).\\n", min_abi, max_abi);')
print('    return 0;')
print('}')
PY

# shellcheck disable=SC2086
"$CC" -arch arm64 -isysroot "$SDK_PATH" "-mmacosx-version-min=$MACOS_MIN" \
  -std=c11 -O1 $SANITIZE -I"$HEADER_DIR" \
  "$VERIFY_C" "$LIB_PATH" -lc++ -o "$VERIFY_BIN"

"$VERIFY_BIN"
