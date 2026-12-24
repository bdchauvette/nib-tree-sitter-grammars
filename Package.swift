// swift-tools-version: 6.2
import PackageDescription

// Updated automatically by `Scripts/release.sh` or `.github/workflows/release.yml`.
// For local development against a freshly built `.build/NibTreeSitterGrammars.xcframework`,
// temporarily replace `url:` + `checksum:` below with `path: ".build/NibTreeSitterGrammars.xcframework"`.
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
            url: "https://github.com/bdchauvette/nib-tree-sitter-grammars/releases/download/v2026.12.0/NibTreeSitterGrammars.xcframework.zip",
            checksum: "0000000000000000000000000000000000000000000000000000000000000000"
        ),
    ]
)
