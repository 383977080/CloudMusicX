import SwiftUI
import AVKit
import MediaPlayer
import Combine

// Align the track in the volume row's coordinate space after UIKit lays out
// the control. Track bounds can differ from the thumb and the outer view.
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
            guard !bounds.isEmpty else { return }
            slider.frame = bounds
            slider.layoutIfNeeded()

            let track = trackRect(in: slider) ?? slider.volumeSliderRect(forBounds: slider.bounds)
            guard !track.isEmpty, track.midY.isFinite else { return }
            slider.center.y += slider.bounds.midY - track.midY
        }

        // Only use public UISlider geometry. Some outputs have no adjustable
        // slider, in which case MPVolumeView supplies its own layout rect.
        private func trackRect(in view: UIView) -> CGRect? {
            if let control = view as? UISlider, !control.isHidden {
                let track = control.trackRect(forBounds: control.bounds)
                if !track.isEmpty { return control.convert(track, to: slider) }
            }
            for child in view.subviews where !child.isHidden {
                if let rect = trackRect(in: child) { return rect }
            }
            return nil
        }
    }

    func makeUIView(context: Context) -> Container { Container(frame: .zero) }
    func updateUIView(_ view: Container, context: Context) {}
}

struct VolumeRow: View {
    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            speaker("speaker.fill", width: 10)
            SystemVolume().frame(height: 40)
            speaker("speaker.wave.3.fill", width: 20)
        }
        .foregroundStyle(.white.opacity(0.72))
    }

    private func speaker(_ symbol: String, width: CGFloat) -> some View {
        Image(systemName: symbol)
            .resizable().scaledToFit()
            .frame(width: width, height: 14)
            .frame(height: 40, alignment: .center)
            .accessibilityHidden(true)
    }
}

private struct AudioDestination {
    let name: String?
    let symbol: String
    static let local = Self(name: nil, symbol: "airplayaudio")

    @MainActor static func current() -> Self {
        let outputs = AVAudioSession.sharedInstance().currentRoute.outputs
        guard let port = outputs.first else { return local }
        if outputs.count > 1 {
            return Self(name: outputs.map(\.portName).joined(separator: "、"), symbol: "hifispeaker.2.fill")
        }
        return destination(type: port.portType, name: port.portName)
    }

    static func destination(type: AVAudioSession.Port, name title: String) -> Self {
        if type == .builtInSpeaker || type == .builtInReceiver { return local }
        let key = title.lowercased().replacingOccurrences(of: " ", with: "")
        let symbol: String
        if key.contains("airpodsmax") { symbol = "airpodsmax" }
        else if key.contains("airpodspro") { symbol = "airpodspro" }
        else if key.contains("airpods") { symbol = "airpods" }
        else if key.contains("homepodmini") { symbol = "homepodmini.fill" }
        else if key.contains("homepod") { symbol = "homepod.fill" }
        else if key.contains("appletv") { symbol = "appletv.fill" }
        else {
            switch type {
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
        RoutePicker(label: "正在播放设备，" + (route.name ?? "内置扬声器"), presenting: $presenting)
            .frame(maxWidth: .infinity).frame(height: 44)
            .overlay {
                Image(systemName: route.symbol)
                    .font(.system(size: 21, weight: .medium))
                    .frame(width: 44, height: 44)
                    .contentTransition(.symbolEffect(.replace))
                    .allowsHitTesting(false).accessibilityHidden(true)
            }
            // The caption is outside the icon's layout so changing routes never
            // moves the three buttons relative to each other.
            .overlay(alignment: .top) {
                if let name = route.name {
                    Text(name).font(.caption.weight(.semibold))
                        .lineLimit(1).minimumScaleFactor(0.78).truncationMode(.middle)
                        .offset(y: 38)
                        .allowsHitTesting(false).accessibilityHidden(true)
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: AVAudioSession.routeChangeNotification)
                .receive(on: RunLoop.main)) { _ in route = .current() }
            .onChange(of: presenting) { if !presenting { route = .current() } }
    }
}
