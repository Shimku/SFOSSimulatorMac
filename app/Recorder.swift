// Screen recording: QEMU's VNC framebuffer into an H.264 .mov with AVFoundation, 30 frames a
// second. Used by File > Record Screen and by `sfsim record` (this binary run with --record).
// The video keeps the orientation the phone had when the recording started.
// SPDX-License-Identifier: Apache-2.0
import AVFoundation
import CoreVideo

final class ScreenRecorder {
    let url: URL
    private let client: VNCClient
    private let writer: AVAssetWriter
    private let input: AVAssetWriterInput
    private let adaptor: AVAssetWriterInputPixelBufferAdaptor
    private let queue = DispatchQueue(label: "sfsim.recorder")
    private let width: Int, height: Int
    private var timer: DispatchSourceTimer?
    private var t0: Double = 0
    private var frames = 0
    private var lastPTS = CMTime.negativeInfinity

    /// rotation: clockwise degrees to turn the phone's pixels for viewing (0, 90, 180, 270)
    init(client: VNCClient, url: URL, rotation: Int) throws {
        self.client = client; self.url = url
        width = client.width; height = client.height
        guard width > 0, height > 0 else { throw NSError(domain: "sfsim", code: 1, userInfo: [NSLocalizedDescriptionKey: "no picture from the simulator yet"]) }
        try? FileManager.default.removeItem(at: url)
        writer = try AVAssetWriter(outputURL: url, fileType: .mov)
        input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: width, AVVideoHeightKey: height,
            AVVideoCompressionPropertiesKey: [AVVideoAverageBitRateKey: 8_000_000,
                                              AVVideoExpectedSourceFrameRateKey: 30,
                                              AVVideoProfileLevelKey: AVVideoProfileLevelH264HighAutoLevel],
        ])
        input.expectsMediaDataInRealTime = true
        // exact quarter turns (rotationAngle leaves ~1e-16 residues that AVFoundation may refuse)
        switch rotation {
        case 90: input.transform = CGAffineTransform(a: 0, b: 1, c: -1, d: 0, tx: 0, ty: 0)
        case 180: input.transform = CGAffineTransform(a: -1, b: 0, c: 0, d: -1, tx: 0, ty: 0)
        case 270: input.transform = CGAffineTransform(a: 0, b: -1, c: 1, d: 0, tx: 0, ty: 0)
        default: break
        }
        adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: width, kCVPixelBufferHeightKey as String: height,
        ])
        writer.add(input)
        guard writer.startWriting() else { throw writer.error ?? NSError(domain: "sfsim", code: 2) }
        writer.startSession(atSourceTime: .zero)
    }

    func start() {
        t0 = CFAbsoluteTimeGetCurrent()
        let t = DispatchSource.makeTimerSource(queue: queue)
        t.schedule(deadline: .now(), repeating: .milliseconds(33), leeway: .milliseconds(3))
        t.setEventHandler { [weak self] in self?.capture() }
        timer = t
        t.resume()
    }

    private func capture() {
        guard writer.status == .writing, input.isReadyForMoreMediaData, let pool = adaptor.pixelBufferPool else { return }
        var pb: CVPixelBuffer?
        guard CVPixelBufferPoolCreatePixelBuffer(nil, pool, &pb) == kCVReturnSuccess, let pb else { return }
        CVPixelBufferLockBaseAddress(pb, [])
        let ok = client.copyFrame(into: CVPixelBufferGetBaseAddress(pb)!, bytesPerRow: CVPixelBufferGetBytesPerRow(pb),
                                  width: width, height: height)
        CVPixelBufferUnlockBaseAddress(pb, [])
        guard ok else { return }   // the screen changed size (another profile): keep the last frames
        // microseconds, strictly increasing: a repeated timestamp (the last frame at stop can come
        // within a millisecond of the one before) makes the writer fail
        let pts = CMTime(seconds: CFAbsoluteTimeGetCurrent() - t0, preferredTimescale: 1_000_000)
        guard pts > lastPTS else { return }
        if adaptor.append(pb, withPresentationTime: pts) { frames += 1; lastPTS = pts }
    }

    /// Stops and writes the file; done(error) on the main queue.
    func finish(_ done: @escaping (Error?) -> Void) {
        queue.async { [self] in
            timer?.cancel(); timer = nil
            capture()   // the last moment, so a still screen still lasts until now
            input.markAsFinished()
            writer.finishWriting { [self] in
                let err = writer.status == .completed && frames > 0 ? nil
                    : (writer.error ?? NSError(domain: "sfsim", code: 3, userInfo: [NSLocalizedDescriptionKey: "no frames recorded"]))
                DispatchQueue.main.async { done(err) }
            }
        }
    }
}

/// `SailfishSimulator --record OUT.mov [--seconds N]`: record without a window (sfsim record),
/// until N seconds pass or Ctrl+C / SIGTERM.
func recordFromCommandLine(_ args: [String]) -> Never {
    setvbuf(stdout, nil, _IOLBF, 0)   // keep "recording to" before any error, also when piped
    func fail(_ m: String) -> Never { FileHandle.standardError.write(("sfsim record: " + m + "\n").data(using: .utf8)!); exit(1) }
    guard let i = args.firstIndex(of: "--record"), i + 1 < args.count else { fail("usage: --record OUT.mov [--seconds N]") }
    let url = URL(fileURLWithPath: args[i + 1])
    var seconds: Double?
    if let j = args.firstIndex(of: "--seconds"), j + 1 < args.count { seconds = Double(args[j + 1]) }
    let client = VNCClient(path: vncSocket)
    let gotFrame = DispatchSemaphore(value: 0)
    var first = true
    client.onFrame = { if first { first = false; gotFrame.signal() } }
    do { try client.connect() } catch { fail("the simulator is not running (sfsim start)") }
    guard gotFrame.wait(timeout: .now() + 10) == .success else { fail("no picture from the simulator") }
    let names = orientationNames
    let o = (try? String(contentsOfFile: orientationFile, encoding: .utf8))?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "portrait"
    let rotation = [0, 270, 180, 90][names.firstIndex(of: o) ?? 0]
    let rec: ScreenRecorder
    do { rec = try ScreenRecorder(client: client, url: url, rotation: rotation) } catch { fail(error.localizedDescription) }
    rec.start()
    print("recording to \(url.path)" + (seconds == nil ? " (Ctrl+C to stop)" : ""))
    func stop() {
        rec.finish { err in
            client.disconnect()
            if let err {
                let e = err as NSError
                let why = (e.userInfo[NSUnderlyingErrorKey] as? NSError).map { " (\($0.domain) \($0.code))" } ?? ""
                fail("\(e.localizedDescription) [\(e.domain) \(e.code)]\(why)")
            }
            print("saved \(url.path)")
            exit(0)
        }
    }
    signal(SIGINT, SIG_IGN); signal(SIGTERM, SIG_IGN)
    let sources = [SIGINT, SIGTERM].map { s -> DispatchSourceSignal in
        let src = DispatchSource.makeSignalSource(signal: s, queue: .main)
        src.setEventHandler { stop() }
        src.resume()
        return src
    }
    _ = sources
    if let seconds { DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { stop() } }
    dispatchMain()
}
