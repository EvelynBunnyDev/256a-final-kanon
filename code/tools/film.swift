// film.swift: turn `chuck main.ck:film` output into an mp4 (no screen recorder needed)
//
//   film/frames.txt   one line per rendered frame: "<png path> <seconds>"
//   kanon-take.wav    the clean audio, started on the same chuck sample as frame 0
//
// usage:  swift tools/film.swift film/frames.txt kanon-take.wav kanon.mp4 [fps] [mbps] [width]
//         e.g. the web copy: ... kanon-web.mp4 30 3 1280
// macOS only (AVFoundation). H.264 video + AAC audio, at the frames' native size.
// author: Evelyn Song, Music 256A, fall 2026
//
// why two inputs: the film pass renders far slower than real time (it saves a
// png per frame), so it can't record clean audio as it goes. instead the day is played
// twice from the same seed: once in real time to record the wav
// (main.ck:auto:rec), once slowly to save the frames (main.ck:film). both
// passes run on the same simulated clock, so a frame logged at t seconds
// belongs with the sound at t seconds of the wav. this tool just lays the
// frames on a steady fps timeline and puts the wav under them.
//
// steps: read the frame log, write a video-only mp4, then mux it with the
// audio into the final file (and delete the video-only temp file).

import Foundation
import AVFoundation
import CoreGraphics
import ImageIO

// arguments. fps = output frame rate, mbps = average H.264 bitrate in
// megabits per second, width = output width in pixels (0 keeps the frames'
// own size; height follows the aspect ratio).
let args = CommandLine.arguments
guard args.count >= 4 else { print("usage: swift film.swift frames.txt take.wav out.mp4 [fps]"); exit(1) }
let framesTxt = args[1], wavPath = args[2], outPath = args[3]
let fps = args.count > 4 ? Int32(args[4])! : 30
let mbps = args.count > 5 ? Double(args[5])! : 14
let outW = args.count > 6 ? Int(args[6])! : 0

// --- read the frame log ---
// one rendered frame: its png and its time in seconds since the film started
struct Frame { let path: String; let t: Double }
let baseDir = (framesTxt as NSString).deletingLastPathComponent
var frames: [Frame] = []
for line in try! String(contentsOfFile: framesTxt, encoding: .utf8).split(separator: "\n") {
    // the time is the last field, so a path that contains spaces still works
    let parts = line.split(separator: " ")
    guard parts.count >= 2, let t = Double(parts.last!) else { continue }
    var p = String(parts.dropLast().joined(separator: " "))
    // the log holds absolute paths. if the folder moved since, look for the
    // png beside frames.txt instead
    if !FileManager.default.fileExists(atPath: p) { p = baseDir + "/" + (p as NSString).lastPathComponent }
    frames.append(Frame(path: p, t: t))
}
guard !frames.isEmpty else { print("no frames"); exit(1) }

// decode one png into a CGImage (nil if it can't be read)
func load(_ path: String) -> CGImage? {
    guard let src = CGImageSourceCreateWithURL(URL(fileURLWithPath: path) as CFURL, nil) else { return nil }
    return CGImageSourceCreateImageAtIndex(src, 0, nil)
}
guard let first = load(frames[0].path) else { print("can't read", frames[0].path); exit(1) }
// output size. when scaling, the height is rounded to an even number:
// H.264 stores color at half resolution (4:2:0), so odd sizes are refused.
let W = outW > 0 ? outW : first.width
let H = outW > 0 ? Int((Double(first.height) * Double(outW) / Double(first.width)).rounded() / 2) * 2 : first.height
// the film is as long as the last frame's timestamp
let duration = frames.last!.t
print("frames: \(frames.count), \(first.width)x\(first.height) -> \(W)x\(H), \(String(format: "%.1f", duration)) s")

// --- video track ---
// first write a silent video to a temp file next to the output
let tmpURL = URL(fileURLWithPath: outPath + ".video.mp4")
try? FileManager.default.removeItem(at: tmpURL)
let writer = try! AVAssetWriter(outputURL: tmpURL, fileType: .mp4)
let vin = AVAssetWriterInput(mediaType: .video, outputSettings: [
    AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: W, AVVideoHeightKey: H,
    AVVideoCompressionPropertiesKey: [AVVideoAverageBitRateKey: Int(mbps * 1_000_000), AVVideoProfileLevelKey: AVVideoProfileLevelH264HighAutoLevel]])
// the adaptor hands out reusable pixel buffers from a pool. 32ARGB matches
// the CGContext below (alpha byte first, ignored), so drawing needs no swizzle.
let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: vin, sourcePixelBufferAttributes: [
    kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32ARGB, kCVPixelBufferWidthKey as String: W, kCVPixelBufferHeightKey as String: H])
writer.add(vin)
writer.startWriting(); writer.startSession(atSourceTime: .zero)

// resample the log onto a fixed-rate timeline. output frame i shows at
// i / fps seconds. the rendered frames are usually at exactly that rate
// already (the film pass steps 1/30 s of sim time per frame), but holding
// the newest frame keeps it correct for any fps or an uneven log: frames are
// repeated or skipped as needed, and the timing always follows the audio.
let total = Int(duration * Double(fps))
var fi = 0
var lastImg: CGImage = first
var lastIdx = 0
for i in 0..<total {
    let t = Double(i) / Double(fps)
    // the newest rendered frame at time t
    while fi + 1 < frames.count && frames[fi + 1].t <= t { fi += 1 }
    // only decode a png when the frame actually changes
    if fi != lastIdx, let img = load(frames[fi].path) { lastImg = img; lastIdx = fi }
    // back-pressure: wait (2 ms at a time) until the encoder can take more
    while !vin.isReadyForMoreMediaData { usleep(2000) }
    var pb: CVPixelBuffer?
    CVPixelBufferPoolCreatePixelBuffer(nil, adaptor.pixelBufferPool!, &pb)
    CVPixelBufferLockBaseAddress(pb!, [])
    let ctx = CGContext(data: CVPixelBufferGetBaseAddress(pb!), width: W, height: H, bitsPerComponent: 8,
                        bytesPerRow: CVPixelBufferGetBytesPerRow(pb!), space: CGColorSpace(name: CGColorSpace.sRGB)!,
                        bitmapInfo: CGImageAlphaInfo.noneSkipFirst.rawValue)!
    // draw the png straight into the buffer, scaling it to W x H if needed
    ctx.draw(lastImg, in: CGRect(x: 0, y: 0, width: W, height: H))
    CVPixelBufferUnlockBaseAddress(pb!, [])
    // timestamp = i / fps seconds, exact (a rational time, no float drift)
    adaptor.append(pb!, withPresentationTime: CMTime(value: CMTimeValue(i), timescale: fps))
    // progress line every 10 seconds of film
    if i % (Int(fps) * 10) == 0 { print("  \(i / Int(fps)) s") }
}
vin.markAsFinished()
// the writer and the exporters finish on a background queue. this script has
// no run loop, so it blocks on a semaphore until each one signals it is done.
let sem = DispatchSemaphore(value: 0)
writer.finishWriting { sem.signal() }
sem.wait()

// --- mux with the wav ---
// build a composition: the video track from the temp file, plus the first
// audio track of the wav (or m4a), both starting at time zero. the audio is
// cut to the shorter of the two, so sound never runs on past the picture.
// if the audio file has no audio track, the film is simply silent.
let comp = AVMutableComposition()
let vAsset = AVURLAsset(url: tmpURL), aAsset = AVURLAsset(url: URL(fileURLWithPath: wavPath))
let vTrack = vAsset.tracks(withMediaType: .video)[0]
let range = CMTimeRange(start: .zero, duration: vAsset.duration)
let cv = comp.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid)!
try! cv.insertTimeRange(range, of: vTrack, at: .zero)
if let aTrack = aAsset.tracks(withMediaType: .audio).first {
    let ca = comp.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid)!
    let ar = CMTimeRange(start: .zero, duration: CMTimeMinimum(vAsset.duration, aAsset.duration))
    try! ca.insertTimeRange(ar, of: aTrack, at: .zero)
}
let outURL = URL(fileURLWithPath: outPath)
try? FileManager.default.removeItem(at: outURL)
let ex = AVAssetExportSession(asset: comp, presetName: AVAssetExportPresetPassthrough)!
ex.outputURL = outURL; ex.outputFileType = .mp4
// passthrough can't take PCM into mp4; fall back to re-encode when needed
// passthrough copies the tracks as they are: fast, and no second generation
// of H.264 loss. it works when the audio is already AAC (package.sh converts
// the wav to m4a for the web copy). a plain wav is PCM, which mp4 can't hold,
// so passthrough fails and the second export re-encodes everything instead.
ex.exportAsynchronously { sem.signal() }
sem.wait()
if ex.status != .completed {
    print("passthrough failed (\(ex.error?.localizedDescription ?? "?")), re-encoding")
    let ex2 = AVAssetExportSession(asset: comp, presetName: AVAssetExportPresetHighestQuality)!
    ex2.outputURL = outURL; ex2.outputFileType = .mp4
    ex2.exportAsynchronously { sem.signal() }
    sem.wait()
    if ex2.status != .completed { print("export failed:", ex2.error ?? "?"); exit(1) }
}
try? FileManager.default.removeItem(at: tmpURL)
print("wrote", outPath)
