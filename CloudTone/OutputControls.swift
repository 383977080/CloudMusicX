import SwiftUI
import AVKit
import MediaPlayer
import Combine

// Keep the system volume control and align its thumb, not its outer UIKit frame.
private struct SystemVolume: UIViewRepresentable {
    final class Container: UIView {
        let slider = MPVolumeView(frame: .zero)

        override init(frame: CGRect) {
            super.init(frame: frame)
            slider.showsRouteButton = false
            slider.tintColor = .white
            addSubview(slider)
        }
        required init?(coder: NSCoder) { return nil }

        override func layoutSubviews() {
            super.layoutSubviews()
            slider.bounds = CGRect(x: 0, y: 0, width: bounds.width, height: 32)
            let rect = slider.volumeSliderRect(forBounds: slider.bounds)
            let thumb = slider.volumeThumbRect(forBounds: slider.bounds, volumeSliderRect: rect, value: 0.5)
            let center = thumb.isEmpty ? rect.midY : thumb.midY
            let correction = center > 0 ? min(6, max(-6, slider.bounds.midY - center)) : 0
            slider.center = CGPoint(x: bounds.midX, y: bounds.midY + correction)
        }
    }

    func makeUIView(context: Context) -> Container { Container(frame: .zero) }
    func updateUIView(_ view: Container, context: Context) {}
}

struct VolumeRow: View {
    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            Image(systemName: "speaker.fill").accessibilityHidden(true)
            SystemVolume().frame(height: 40)
            Image(systemName: "speaker.wave.3.fill").accessibilityHidden(true)
        }
        .font(.system(size: 14, weight: .medium))
        .foregroundStyle(.white.opacity(0.72))
    }
}

private struct AudioDestination {
    let name: String
    let symbol: String

    @MainActor static func current() -> Self {
        let outputs = AVAudioSession.sharedInstance().currentRoute.outputs
        let local = UIDevice.current.userInterfaceIdiom == .pad
            ? Self(name: "iPad", symbol: "ipad") : Self(name: "iPhone", symbol: "iphone")
        guard let port = outputs.first else { return local }
        if outputs.count > 1 {
            return Self(name: outputs.map(\.portName).joined(separator: "、"), symbol: "hifispeaker.2.fill")
        }
        let title = port.portName
        let key = title.lowercased().replacingOccurrences(of: " ", with: "")
        let symbol: String
        if key.contains("airpodsmax") { symbol = "airpodsmax" }
        else if key.contains("airpodspro") { symbol = "airpodspro" }
        else if key.contains("airpods") { symbol = "airpods" }
        else if key.contains("homepodmini") { symbol = "homepodmini.fill" }
        else if key.contains("homepod") { symbol = "homepod.fill" }
        else if key.contains("appletv") { symbol = "appletv.fill" }
        else {
            switch port.portType {
            case .builtInSpeaker, .builtInReceiver: return local
            case .carAudio: symbol = "car.fill"
            case .airPlay: symbol = "airplayaudio"
            case .HDMI: symbol = "tv.fill"
            case .usbAudio, .lineOut: symbol = "hifispeaker.fill"
            case .headphones, .bluetoothA2DP, .bluetoothHFP, .bluetoothLE:
                symbol = key.contains("speaker") || title.contains("音箱") ? "hifispeaker.fill" : "headphones"
            default: symbol = "airplayaudio"
            }
        }
        return Self(name: title.isEmpty ? "音频输出" : title, symbol: symbol)
    }
}

private struct RoutePicker: UIViewRepresentable {
    let label: String
    @Binding var presenting: Bool

    final class Coordinator: NSObject, AVRoutePickerViewDelegate {
        let state: Binding<Bool>
        init(_ state: Binding<Bool>) { self.state = state }
        func routePickerViewWillBeginPresentingRoutes(_ routePickerView: AVRoutePickerView) {
            state.wrappedValue = true
        }
        func routePickerViewDidEndPresentingRoutes(_ routePickerView: AVRoutePickerView) {
            state.wrappedValue = false
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator($presenting) }
    func makeUIView(context: Context) -> AVRoutePickerView {
        let picker = AVRoutePickerView()
        picker.tintColor = .clear
        picker.activeTintColor = .clear
        picker.delegate = context.coordinator
        return picker
    }
    func updateUIView(_ view: AVRoutePickerView, context: Context) {
        view.accessibilityLabel = label
    }
}

struct OutputButton: View {
    @Binding var presenting: Bool
    @State private var route = AudioDestination.current()

    var body: some View {
        RoutePicker(label: "正在播放设备，" + route.name, presenting: $presenting)
            .frame(maxWidth: .infinity).frame(height: 52)
            .overlay {
                VStack(spacing: 4) {
                    Image(systemName: route.symbol)
                        .font(.system(size: 22, weight: .medium))
                        .frame(height: 26)
                        .contentTransition(.symbolEffect(.replace))
                    Text(route.name).font(.caption.weight(.semibold))
                        .lineLimit(1).minimumScaleFactor(0.78)
                        .truncationMode(.middle)
                }.allowsHitTesting(false).accessibilityHidden(true)
            }
            .onReceive(NotificationCenter.default.publisher(for: AVAudioSession.routeChangeNotification)
                .receive(on: RunLoop.main)) { _ in route = .current() }
            .onChange(of: presenting) { if !presenting { route = .current() } }
    }
}
