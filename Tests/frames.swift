import Foundation
import AVFoundation
import ImageIO
let asset = AVURLAsset(url: URL(fileURLWithPath: CommandLine.arguments[1]))
let frames = AVAssetImageGenerator(asset: asset)
frames.maximumSize = CGSize(width: 214, height: 470)
frames.appliesPreferredTrackTransform = true
frames.requestedTimeToleranceBefore = CMTime(seconds: 0.1, preferredTimescale: 600)
frames.requestedTimeToleranceAfter = CMTime(seconds: 0.1, preferredTimescale: 600)
let length = asset.duration.seconds
if length.isFinite && length > 0 {
    let total = Int(length * 6)
    for n in max(0, total - 420)..<total {
        autoreleasepool {
            let time = CMTime(seconds: Double(n)/6, preferredTimescale: 600)
            let url = URL(fileURLWithPath: String(format: "images/drag/%05d.jpg", n))
            if let cg = try? frames.copyCGImage(at: time, actualTime: nil),
               let dst = CGImageDestinationCreateWithURL(url as CFURL, "public.jpeg" as CFString, 1, nil) {
                CGImageDestinationAddImage(dst, cg, [kCGImageDestinationLossyCompressionQuality: 0.78] as CFDictionary)
                CGImageDestinationFinalize(dst)
            }
        }
    }
}
