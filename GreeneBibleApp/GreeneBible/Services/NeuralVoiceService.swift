import Foundation
import AVFoundation

#if canImport(SherpaOnnx)
import SherpaOnnx
#endif

/// Neural TTS engine wrapper: Kokoro-82M (int8) via sherpa-onnx, running fully
/// on-device with no network dependency after first download.
/// Model files are hosted on our own GitHub release (GreeneEye/GreeneBible v0.2.0).
///
/// IMPORTANT: This is an ObservableObject so the Settings UI can react when the
/// engine finishes loading (or fails to). Without @Published state, SwiftUI shows
/// a frozen "Download" button / stale speaker list because it never learns that
/// `isEngineReady` flipped from false to true off the main thread.
final class NeuralVoiceService: ObservableObject {
    static let shared = NeuralVoiceService()

    /// Files needed for the English voice pack, in download order.
    static let modelFiles: [(name: String, minBytes: Int)] = [
        ("model.int8.onnx", 134_000_000),
        ("voices.bin", 5_700_000),
        ("tokens.txt", 1_000),
        ("lexicon-en-us.txt", 6_200_000),
    ]

    /// Official Kokoro v0.19 English speaker bank, in the exact order stored in
    /// voices.bin (sid 0..10). Labels must match this file or speakers sound identical.
    static var voiceNames: [String] {
        ["af", "af_bella", "af_nicole", "af_sarah", "af_sky",
         "am_adam", "am_michael", "bf_emma", "bf_isabella",
         "bm_george", "bm_lewis"]
    }

    @Published private(set) var isEngineReady = false
    @Published private(set) var isBuildingEngine = false
    /// Set when the engine failed to build despite files being present, so Settings
    /// can offer a "Retry / Re-download" action instead of hiding the button forever.
    @Published private(set) var engineFailed = false

    private var wrapper: SherpaOnnxOfflineTtsWrapper?
    private let synthQueue = DispatchQueue(label: "neural.voice.synth", qos: .userInitiated)
    private var cancelDownloads = false

    // MARK: - Engine lifecycle

    /// Call at launch: if the model pack is already on disk, build the engine
    /// off-main (loading a 134 MB model must never block the UI).
    func bootstrap() {
        guard FileManager.default.fileExists(atPath: modelDir.appendingPathComponent("model.int8.onnx").path) else { return }
        DispatchQueue.global(qos: .userInitiated).async { self.buildEngine() }
    }

    private var modelDir: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("GreeneVoice", isDirectory: true)
    }

    private func buildEngine(_ completion: ((Bool) -> Void)? = nil) {
        #if canImport(SherpaOnnx)
        let kokoro = sherpaOnnxOfflineTtsKokoroModelConfig(
            model: modelDir.appendingPathComponent("model.int8.onnx").path,
            voices: modelDir.appendingPathComponent("voices.bin").path,
            tokens: modelDir.appendingPathComponent("tokens.txt").path,
            lexicon: modelDir.appendingPathComponent("lexicon-en-us.txt").path)
        let modelConfig = sherpaOnnxOfflineTtsModelConfig(kokoro: kokoro, numThreads: 2, debug: 0)
        var ttsConfig = sherpaOnnxOfflineTtsConfig(model: modelConfig)
        let built = SherpaOnnxOfflineTtsWrapper(config: &ttsConfig)
        // The C wrapper's `tts` pointer is nil if creation failed — detect that.
        let ok = built.tts != nil
        DispatchQueue.main.async {
            self.wrapper = ok ? built : nil
            self.isEngineReady = ok
            self.engineFailed = !ok
            NSLog("GreeneBible: neural engine build \(ok ? "SUCCEEDED" : "FAILED (null tts pointer)")")
            completion?(ok)
        }
        #else
        DispatchQueue.main.async {
            self.isEngineReady = false
            self.engineFailed = true
            completion?(false)
        }
        #endif
    }

    // MARK: - Download (GitHub release assets, resumable by missing-file check)

    /// Downloads any missing model files with progress reporting.
    /// Calls `onProgress` (0...1) and finally `onDone(success:)`.
    func downloadPack(onProgress: @escaping (Double) -> Void,
                      onDone: @escaping (Bool) -> Void) {
        cancelDownloads = false
        try? FileManager.default.createDirectory(at: modelDir, withIntermediateDirectories: true)
        var downloadedBytes = 0
        let totalBytes = Self.modelFiles.reduce(0) { $0 + $1.minBytes }

        func downloadNext(index: Int) {
            guard index < Self.modelFiles.count else {
                if cancelDownloads { onDone(false); return }
                // Building the engine loads a 134 MB model — never block main.
                // buildEngine() publishes its result on the main thread itself,
                // so we just mark "building" here and let the service notify us.
                DispatchQueue.main.async { self.isBuildingEngine = true }
                buildEngine { ready in
                    DispatchQueue.main.async {
                        self.isBuildingEngine = false
                        if ready { onProgress(1.0) }
                        onDone(ready)
                    }
                }
                return
            }
            let file = Self.modelFiles[index]
            let dest = modelDir.appendingPathComponent(file.name)
            if FileManager.default.fileExists(atPath: dest.path),
               (try? FileManager.default.attributesOfItem(atPath: dest.path)[.size] as? Int ?? 0) ?? 0 >= file.minBytes {
                downloadedBytes += file.minBytes
                onProgress(Double(downloadedBytes) / Double(totalBytes))
                downloadNext(index: index + 1)
                return
            }
            let url = URL(string: "https://github.com/GreeneEye/GreeneBible/releases/download/v0.2.0/\(file.name)")!
            let task = URLSession.shared.downloadTask(with: url) { tempURL, _, error in
                DispatchQueue.main.async {
                    defer { downloadNext(index: index + 1) }
                    if self.cancelDownloads || error != nil { onDone(false); return }
                    try? FileManager.default.removeItem(at: dest)
                    do {
                        guard let tempURL else { onDone(false); return }
                        try FileManager.default.moveItem(at: tempURL, to: dest)
                        downloadedBytes += file.minBytes
                    } catch {
                        onDone(false); return
                    }
                    onProgress(Double(downloadedBytes) / Double(totalBytes))
                }
            }
            task.resume()
        }
        downloadNext(index: 0)
    }

    func cancelDownload() { cancelDownloads = true }

    // MARK: - Synthesis & playback

    /// Generates PCM for one text chunk (blocking on `synthQueue`) and plays it.
    /// Called verse-by-verse by SpeechService so highlighting can track progress.
    /// `onFailed` fires instead of silence when the engine or audio session breaks,
    /// letting the caller fall back to a voice that always works.
    func speak(text: String, sid: Int = 0, speed: Float = 1.0,
               onFinished: @escaping () -> Void,
               onFailed: (() -> Void)? = nil) {
        #if canImport(SherpaOnnx)
        guard let wrapper else { (onFailed ?? onFinished)(); return }
        generationCounter += 1
        let myGeneration = generationCounter
        synthQueue.async {
            let config = SherpaOnnxGenerationConfigSwift(silenceScale: 0.25, speed: speed, sid: sid)
            let audio = wrapper.generateWithConfig(text: text, config: config, callback: nil, arg: nil)
            DispatchQueue.main.async {
                // Skip stale results if stop() was called while generating.
                guard myGeneration == self.generationCounter else { onFinished(); return }
                Self.play(samples: audio.samples, sampleRate: audio.sampleRate,
                          onFinished: onFinished, onFailed: onFailed)
            }
        }
        #else
        onFinished()
        #endif
    }

    /// Stops any in-flight neural playback and invalidates pending generations.
    func stopSpeaking() {
        generationCounter += 1
        DispatchQueue.main.async {
            Self.playerNode.stop()
        }
    }

    private var generationCounter = 0

    /// Shared WAV-free PCM playback via AVAudioEngine player node.
    #if canImport(SherpaOnnx)
    private static let engine = AVAudioEngine()
    private static let playerNode = AVAudioPlayerNode()
    private static var currentBuffer: AVAudioPCMBuffer?
    private static var playerAttached = false

    /// Ensures the audio session is .playback and active, then the engine running.
    /// Without an activated session the iPhone routes playback to silence (silent
    /// switch / no category), which is exactly why generated audio never reached
    /// the speakers even though synthesis itself worked.
    private static func ensurePlaybackReady(sampleRate: Double) throws {
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playback, mode: .default, options: [.mixWithOthers])
        try session.setActive(true)

        if !engine.isRunning {
            // Attach exactly once — re-attaching the same node throws.
            if !playerAttached {
                engine.attach(playerNode)
                playerAttached = true
            }
            let fmt = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: sampleRate,
                                    channels: 1, interleaved: false)!
            engine.connect(playerNode, to: engine.mainMixerNode, format: fmt)
            try engine.start()
        }
    }

    private static func play(samples: [Float], sampleRate: Int32,
                             onFinished: @escaping () -> Void,
                             onFailed: (() -> Void)? = nil) {
        guard !samples.isEmpty else { (onFailed ?? onFinished)(); return }
        do {
            try ensurePlaybackReady(sampleRate: Double(sampleRate))
        } catch {
            NSLog("GreeneBible: audio session/engine failed: \(error)")
            (onFailed ?? onFinished)()
            return
        }
        guard let fmt = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: Double(sampleRate),
                                      channels: 1, interleaved: false),
              let buf = AVAudioPCMBuffer(pcmFormat: fmt, frameCapacity: AVAudioFrameCount(samples.count)),
              samples.count <= Int(buf.frameCapacity) else { (onFailed ?? onFinished)(); return }
        buf.frameLength = AVAudioFrameCount(samples.count)
        if let chan = buf.floatChannelData {
            memcpy(chan[0], samples, MemoryLayout<Float>.size * samples.count)
        }

        currentBuffer = buf
        playerNode.stop()
        playerNode.scheduleBuffer(buf, at: nil, options: [], completionHandler: onFinished)
        playerNode.play()
        NSLog("GreeneBible: neural voice scheduled %d samples @ %d Hz", samples.count, sampleRate)
    }
    #endif
}