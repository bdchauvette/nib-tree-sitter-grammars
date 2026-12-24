#!/bin/sh
# Builds NibTreeSitterGrammars.xcframework (arm64 macOS 26+) from pinned grammar commits in grammars.json.
# Usage:
#   sh Scripts/build.sh [--filter a,b,c] [--sanitize=address] [--clean]
set -eu

ROOT_DIR="$(CDPATH='' cd -- "$(dirname -- "$0")/.." && pwd)"
MANIFEST="$ROOT_DIR/grammars.json"
BUILD_DIR="$ROOT_DIR/.build"
SRC_CACHE="$BUILD_DIR/sources"
OBJ_DIR="$BUILD_DIR/obj"
STAGE_DIR="$BUILD_DIR/stage"
HEADER_DIR="$STAGE_DIR/Headers"
LIB_PATH="$STAGE_DIR/libNibTreeSitterGrammars.a"
XCFRAMEWORK_PATH="$BUILD_DIR/NibTreeSitterGrammars.xcframework"
ZIP_PATH="$BUILD_DIR/NibTreeSitterGrammars.xcframework.zip"
CHECKSUM_PATH="$BUILD_DIR/NibTreeSitterGrammars.xcframework.zip.sha256"

FILTER=""
SANITIZE=""
CLEAN=0

for arg in "$@"; do
  case "$arg" in
    --filter=*)
      FILTER="${arg#*=}"
      ;;
    --filter)
      echo "Use --filter=name1,name2" >&2
      exit 2
      ;;
    --sanitize=address)
      SANITIZE="-fsanitize=address -fno-omit-frame-pointer"
      ;;
    --clean)
      CLEAN=1
      ;;
    -h | --help)
      echo "Usage: sh Scripts/build.sh [--filter=a,b] [--sanitize=address] [--clean]"
      exit 0
      ;;
    *)
      echo "Unknown option: $arg" >&2
      exit 2
      ;;
  esac
done

if [ "$CLEAN" -eq 1 ]; then
  rm -rf "$BUILD_DIR"
fi

rm -rf "$OBJ_DIR" "$STAGE_DIR" "$XCFRAMEWORK_PATH" "$ZIP_PATH" "$CHECKSUM_PATH"
mkdir -p "$SRC_CACHE" "$OBJ_DIR" "$HEADER_DIR"

SDK_PATH="$(xcrun --sdk macosx --show-sdk-path)"
MACOS_MIN="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["macos_min_version"])' "$MANIFEST")"
CC="$(xcrun --find clang)"
CXX="$(xcrun --find clang++)"
LD="$(xcrun --find ld)"
AR="$(xcrun --find libtool)"

# Emit tab-separated grammar rows: name\tsymbol\trepo\trev\tsubdir\tinclude_dirs_comma
ROWS_FILE="$BUILD_DIR/grammars.tsv"
python3 - "$MANIFEST" "$FILTER" >"$ROWS_FILE" <<'PY'
import json, sys

data = json.load(open(sys.argv[1]))
filt = set(x.strip() for x in sys.argv[2].split(",") if x.strip()) if sys.argv[2] else None

for g in data["grammars"]:
    if filt is not None and g["name"] not in filt:
        continue
    subdir = g.get("subdir", ".")
    inc = ",".join(g.get("include_dirs", []))
    print("\t".join([g["name"], g["symbol"], g["repo"], g["rev"], subdir, inc]))
PY

if [ ! -s "$ROWS_FILE" ]; then
  echo "No grammars matched filter '$FILTER'." >&2
  exit 1
fi

HEADER_FILE="$HEADER_DIR/NibTreeSitterGrammars.h"
cat >"$HEADER_FILE" <<'EOF'
#ifndef NIB_TREE_SITTER_GRAMMARS_H_
#define NIB_TREE_SITTER_GRAMMARS_H_

typedef struct TSLanguage TSLanguage;

#ifdef __cplusplus
extern "C" {
#endif

EOF

# Shallow-clone each unique (repo, rev) once with zero submodules.
fetch_repo() {
  repo_url="$1"
  rev="$2"
  repo_key="$(printf '%s@%s' "$repo_url" "$rev" | shasum -a 256 | awk '{print substr($1, 1, 16)}')"
  dest="$SRC_CACHE/$repo_key"
  if [ -d "$dest/.git" ]; then
    current_head="$(git -C "$dest" rev-parse HEAD 2>/dev/null || true)"
    if [ "$current_head" = "$rev" ]; then
      printf '%s\n' "$dest"
      return 0
    fi
    rm -rf "$dest"
  fi
  mkdir -p "$dest"
  git -C "$dest" init -q
  git -C "$dest" remote add origin "$repo_url"
  git -C "$dest" fetch -q --depth 1 --no-tags origin "$rev"
  git -C "$dest" checkout -q --detach FETCH_HEAD
  printf '%s\n' "$dest"
}

MERGED_OBJECTS=""
COUNT=0

while IFS="$(printf '\t')" read -r name symbol repo rev subdir inc_csv; do
  COUNT=$((COUNT + 1))
  printf '[%02d] Building %s (%s)...\n' "$COUNT" "$name" "$symbol"

  repo_dir="$(fetch_repo "$repo" "$rev")"
  if [ "$subdir" = "." ]; then
    grammar_dir="$repo_dir"
  else
    grammar_dir="$repo_dir/$subdir"
  fi
  src_dir="$grammar_dir/src"
  parser_c="$src_dir/parser.c"

  if [ ! -f "$parser_c" ]; then
    echo "Error: missing $parser_c for $name ($repo@$rev)" >&2
    exit 1
  fi

  # Assemble include flags
  inc_flags="-I$src_dir"
  if [ -n "$inc_csv" ]; then
    old_ifs="$IFS"
    IFS=','
    for rel_inc in $inc_csv; do
      inc_flags="$inc_flags -I$repo_dir/$rel_inc"
    done
    IFS="$old_ifs"
  fi

  g_obj_dir="$OBJ_DIR/$name"
  mkdir -p "$g_obj_dir"
  parser_o="$g_obj_dir/parser.o"

  # shellcheck disable=SC2086
  "$CC" -arch arm64 -isysroot "$SDK_PATH" "-mmacosx-version-min=$MACOS_MIN" \
    -std=c11 -O2 -DNDEBUG -fPIC -w $SANITIZE $inc_flags \
    -c "$parser_c" -o "$parser_o"

  objs="$parser_o"

  if [ -f "$src_dir/scanner.c" ]; then
    scanner_o="$g_obj_dir/scanner.o"
    # shellcheck disable=SC2086
    "$CC" -arch arm64 -isysroot "$SDK_PATH" "-mmacosx-version-min=$MACOS_MIN" \
      -std=c11 -O2 -DNDEBUG -fPIC -w $SANITIZE $inc_flags \
      -c "$src_dir/scanner.c" -o "$scanner_o"
    objs="$objs $scanner_o"
  elif [ -f "$src_dir/scanner.cc" ]; then
    scanner_o="$g_obj_dir/scanner.o"
    # shellcheck disable=SC2086
    "$CXX" -arch arm64 -isysroot "$SDK_PATH" "-mmacosx-version-min=$MACOS_MIN" \
      -std=c++17 -O2 -DNDEBUG -fPIC -w $SANITIZE $inc_flags \
      -c "$src_dir/scanner.cc" -o "$scanner_o"
    objs="$objs $scanner_o"
  fi

  # Isolate internal helper symbols so different scanners can never collide at link time.
  merged_o="$OBJ_DIR/$name.o"
  # shellcheck disable=SC2086
  "$LD" -r -arch arm64 -exported_symbol "_${symbol}" -o "$merged_o" $objs

  MERGED_OBJECTS="$MERGED_OBJECTS $merged_o"
  printf 'const TSLanguage *%s(void);\n' "$symbol" >>"$HEADER_FILE"
done <"$ROWS_FILE"

cat >>"$HEADER_FILE" <<'EOF'

#ifdef __cplusplus
}
#endif

#endif // NIB_TREE_SITTER_GRAMMARS_H_
EOF

cat >"$HEADER_DIR/module.modulemap" <<'EOF'
module NibTreeSitterGrammars {
    umbrella header "NibTreeSitterGrammars.h"
    export *
}
EOF

echo "Archiving $COUNT grammars into $LIB_PATH..."
# shellcheck disable=SC2086
"$AR" -static -no_warning_for_no_symbols -o "$LIB_PATH" $MERGED_OBJECTS

echo "Creating XCFramework..."
SLICE_DIR="$XCFRAMEWORK_PATH/macos-arm64"
mkdir -p "$SLICE_DIR"
cp "$LIB_PATH" "$SLICE_DIR/libNibTreeSitterGrammars.a"
cp -R "$HEADER_DIR" "$SLICE_DIR/Headers"

cat >"$XCFRAMEWORK_PATH/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>AvailableLibraries</key>
	<array>
		<dict>
			<key>BinaryPath</key>
			<string>libNibTreeSitterGrammars.a</string>
			<key>HeadersPath</key>
			<string>Headers</string>
			<key>LibraryIdentifier</key>
			<string>macos-arm64</string>
			<key>LibraryPath</key>
			<string>libNibTreeSitterGrammars.a</string>
			<key>SupportedArchitectures</key>
			<array>
				<string>arm64</string>
			</array>
			<key>SupportedPlatform</key>
			<string>macos</string>
		</dict>
	</array>
	<key>CFBundlePackageType</key>
	<string>XFWK</string>
	<key>XCFrameworkFormatVersion</key>
	<string>1.0</string>
</dict>
</plist>
PLIST
plutil -lint -s "$XCFRAMEWORK_PATH/Info.plist"

echo "Packaging $ZIP_PATH..."
(cd "$BUILD_DIR" && zip -q -r -y "$(basename "$ZIP_PATH")" "$(basename "$XCFRAMEWORK_PATH")")

CHECKSUM="$(swift package compute-checksum "$ZIP_PATH")"
printf '%s\n' "$CHECKSUM" >"$CHECKSUM_PATH"

echo "Built $COUNT grammars successfully."
echo "Archive:  $ZIP_PATH"
echo "Checksum: $CHECKSUM"
