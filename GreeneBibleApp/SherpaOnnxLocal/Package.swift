// swift-tools-version: 5.9
// Local vendored sherpa-onnx distribution for GreeneBible.
//
// Upstream (k2-fsa/sherpa-onnx) declares a remote onnxruntime-libs binary
// dependency whose macOS xcframework zips contain symlinks that SPM's
// extractor rejects, which breaks resolution even for iOS-only builds.
// This local package vendors exactly what the app needs:
//   - sherpa-onnx v2.0.4 iOS static xcframework (C API + Swift wrapper symbols)
//   - onnxruntime v1.28.2 iOS STATIC xcframework (resolves _OrtGetApiBase and friends)
//   - the upstream Apache-2.0 licensed Swift wrapper source (MIT-style attribution retained)
import PackageDescription

let package = Package(
    name: "SherpaOnnx",
    platforms: [.iOS(.v16)],
    products: [
        .library(name: "SherpaOnnx", targets: ["SherpaOnnx"]),
    ],
    targets: [
        .binaryTarget(
            name: "SherpaOnnxC",
            path: "Binary/sherpa-onnx.xcframework"
        ),
        .binaryTarget(
            name: "OnnxRuntime",
            path: "Binary/onnxruntime.xcframework"
        ),
        .target(
            name: "SherpaOnnx",
            dependencies: ["SherpaOnnxC", "OnnxRuntime"],
            linkerSettings: [
                // sherpa-onnx and ONNX Runtime are C++; ensure libc++ is linked.
                .linkedLibrary("c++"),
            ]
        ),
    ]
)