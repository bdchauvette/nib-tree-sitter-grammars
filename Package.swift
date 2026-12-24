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
            checksum: "78f55e25e120370d934a511d107a68264a6b2979597ee4dde8b2bc090dab76e9"
        ),
    ]
)
