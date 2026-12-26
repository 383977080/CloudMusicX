import Foundation
import AVFoundation
import CoreImage
import ImageIO

func sample() throws {
    let asset = AVURLAsset(url: URL(fileURLWithPath: CommandLine.arguments[1]))
    guard let track = asset.tracks(withMediaType: .video).first else { return }
    let length = asset.duration.seconds
    guard length.isFinite && length > 0 else { return }
    let reader = try AVAssetReader(asset: asset)
    let start = max(0, length - 39)
    reader.timeRange = CMTimeRange(start: CMTime(seconds: start, preferredTimescale: 600), end: asset.duration)
    let output = AVAssetReaderTrackOutput(track: track, outputSettings: [
        kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA
    ])
    output.alwaysCopiesSampleData = false
    reader.add(output)
    let context = CIContext(options: [.cacheIntermediates: false, .useSoftwareRenderer: true])
    guard reader.startReading() else { return }
    var next = 0
    while let sample = output.copyNextSampleBuffer() {
        let n = Int((CMSampleBufferGetPresentationTimeStamp(sample).seconds - start) * 14)
        guard n >= next else { continue }
        next = n + 1
        autoreleasepool {
            guard let buffer = CMSampleBufferGetImageBuffer(sample) else { return }
            let image = CIImage(cvPixelBuffer: buffer).transformed(by: track.preferredTransform)
            let ratio = 206 / image.extent.width
            let scaled = image.transformed(by: CGAffineTransform(scaleX: ratio, y: ratio))
            let url = URL(fileURLWithPath: String(format: "images/drag/%05d.jpg", n))
            if let cg = context.createCGImage(scaled, from: scaled.extent),
               let dst = CGImageDestinationCreateWithURL(url as CFURL, "public.jpeg" as CFString, 1, nil) {
                CGImageDestinationAddImage(dst, cg, [kCGImageDestinationLossyCompressionQuality: 0.74] as CFDictionary)
                CGImageDestinationFinalize(dst)
            }
        }
    }
    print("Sampled through", next)
}
try sample()
