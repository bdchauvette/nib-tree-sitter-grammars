# nib-tree-sitter-grammars

Pre-compiled `arm64` macOS 26+ static `XCFramework` bundling all Tree-sitter C parsers and external
scanners used by [Nib](https://github.com/bdchauvette/nib).

## Why a pre-bundled XCFramework?

- **Fast SwiftPM resolution:** Nib depends on one binary target instead of 60+ individual grammar
  repositories.
- **No upstream SwiftPM manifest bugs:** Grammars are shallow-cloned at pinned commit SHAs (no
  `--recursive` submodules) and compiled directly from `src/parser.c` + `src/scanner.c` with
  `-O2 -DNDEBUG`, avoiding missing `Package.swift` files, broken relative `FileManager.fileExists`
  scanner checks, and debug `stderr` logging.
- **Zero symbol collisions:** Each grammar's object files are pre-linked with
  `ld -r -exported_symbol _tree_sitter_<name>` before archiving so helper functions in different
  `scanner.c` files cannot collide.
- **Queries stay in Nib:** Highlight queries (`.scm`) live in `nib/Sources/EditorCore/Queries/` so
  highlighting changes never require rebuilding the binary archive.

## Usage in `Package.swift`

```swift
dependencies: [
    .package(url: "https://github.com/bdchauvette/nib-tree-sitter-grammars", from: "2026.12.0"),
]
```

```swift
import NibTreeSitterGrammars
import SwiftTreeSitter

let lang = Language(language: tree_sitter_swift())
```

## Building & Verifying Locally

Requires macOS 26+ with Xcode (`xcodebuild -create-xcframework`).

```sh
# Build the full XCFramework + zip (with bundled THIRD_PARTY_NOTICES.txt) and print its checksum
sh Scripts/build.sh

# Build a subset for fast local testing
sh Scripts/build.sh --filter=swift,fish,sql

# Compile and run the C symbol & ABI smoke test (optionally with AddressSanitizer)
sh Scripts/verify.sh
sh Scripts/build.sh --sanitize=address && sh Scripts/verify.sh --sanitize=address

# Regenerate THIRD_PARTY_LICENSES.md from grammars.json
sh Scripts/generate-licenses.sh
```

## Adding or Updating a Grammar

1. Add or update an entry in `grammars.json` (pinning an exact commit SHA in `rev`).
2. Run `sh Scripts/build.sh --filter=<name> && sh Scripts/verify.sh --filter=<name>`.
3. Run `sh Scripts/generate-licenses.sh` to update `THIRD_PARTY_LICENSES.md`.
4. Trigger the **Release** workflow in GitHub Actions (or run `sh Scripts/release.sh <version>`) to
   build the release archive, publish the GitHub Release asset, and update `Package.swift` with the
   computed checksum.

## Acknowledgments

Inspired by [CodeEditLanguages](https://github.com/CodeEditApp/CodeEditLanguages), which pioneered
pre-compiling Tree-sitter grammars into a single SwiftPM binary `XCFramework` for macOS editors.

## License

Build scripts and packaging metadata are licensed under [0BSD](LICENSE). Bundled grammar sources
are subject to their respective upstream licenses listed in [THIRD_PARTY_LICENSES.md](THIRD_PARTY_LICENSES.md);
full upstream copyright notices, license texts, and `NOTICE` files are bundled as
`THIRD_PARTY_NOTICES.txt` inside each release `NibTreeSitterGrammars.xcframework` archive and
attached to each GitHub Release.
