#!/bin/sh
# Builds, verifies, updates Package.swift + VERSION + THIRD_PARTY_LICENSES.md for a new release.
# Usage:
#   sh Scripts/release.sh <version>
# Example:
#   sh Scripts/release.sh 2026.12.0
set -eu

if [ "$#" -ne 1 ]; then
  echo "Usage: sh Scripts/release.sh <version>" >&2
  exit 2
fi

VERSION="$1"
TAG="v${VERSION}"
ROOT_DIR="$(CDPATH='' cd -- "$(dirname -- "$0")/.." && pwd)"
ZIP_PATH="$ROOT_DIR/.build/NibTreeSitterGrammars.xcframework.zip"
NOTICES_PATH="$ROOT_DIR/.build/THIRD_PARTY_NOTICES.txt"
CHECKSUM_PATH="$ROOT_DIR/.build/NibTreeSitterGrammars.xcframework.zip.sha256"

sh "$ROOT_DIR/Scripts/build.sh" --clean
sh "$ROOT_DIR/Scripts/verify.sh"
sh "$ROOT_DIR/Scripts/generate-licenses.sh"

CHECKSUM="$(tr -d '[:space:]' <"$CHECKSUM_PATH")"
URL="https://github.com/bdchauvette/nib-tree-sitter-grammars/releases/download/${TAG}/NibTreeSitterGrammars.xcframework.zip"

printf '%s\n' "$VERSION" >"$ROOT_DIR/VERSION"

cat >"$ROOT_DIR/Package.swift" <<EOF
// swift-tools-version: 6.2
import PackageDescription

// Updated automatically by \`Scripts/release.sh\` or \`.github/workflows/release.yml\`.
// For local development against a freshly built \`.build/NibTreeSitterGrammars.xcframework\`,
// temporarily replace \`url:\` + \`checksum:\` below with \`path: ".build/NibTreeSitterGrammars.xcframework"\`.
let package = Package(
    name: "NibTreeSitterGrammars",
    platforms: [
        .macOS(.v26),
    ],
    products: [
        .library(
            name: "NibTreeSitterGrammars",
            targets: ["NibTreeSitterGrammars"]
        ),
    ],
    targets: [
        .binaryTarget(
            name: "NibTreeSitterGrammars",
            url: "${URL}",
            checksum: "${CHECKSUM}"
        ),
    ]
)
EOF

echo ""
echo "Prepared release ${TAG}:"
echo "  Archive:  ${ZIP_PATH}"
echo "  Notices:  ${NOTICES_PATH}"
echo "  Checksum: ${CHECKSUM}"
echo ""
echo "Next steps:"
echo "  git add VERSION Package.swift THIRD_PARTY_LICENSES.md grammars.json"
echo "  git commit -m \"chore(release): ${TAG}\""
echo "  git tag ${TAG}"
echo "  git push origin main ${TAG}"
echo "  gh release create ${TAG} \"${ZIP_PATH}\" \"${CHECKSUM_PATH}\" \"${NOTICES_PATH}\" --title \"${TAG}\" --generate-notes"
