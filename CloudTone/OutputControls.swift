import SwiftUI
import AVKit
import MediaPlayer
import Combine

// MPVolumeView keeps native dragging, accessibility and output routing. Its
// track's vertical inset varies by device, so draw the level on our own axis.
private struct SystemVolume: UIViewRepresentable {
    func makeUIView(context: Context) -> MPVolumeView {
        let control = MPVolumeView(frame: .zero)
        control.showsRouteButton = false
        // Mask only the native drawing, keeping its controls interactive.
        control.layer.mask = CALayer()
        return control
    }

    func updateUIView(_ control: MPVolumeView, context: Context) {}
}

private struct VolumeTrack: View {
    @State private var volume = AVAudioSession.sharedInstance().outputVolume

    var body: some View {
        GeometryReader { geometry in
            let width = geometry.size.width
            let thumb = min(width, 30)
            let level = min(1, max(0, CGFloat(volume)))
            let travel = (width - thumb) * level
            ZStack(alignment: .leading) {
                Capsule().fill(.white.opacity(0.23)).frame(height: 6)
                Capsule().fill(.white.opacity(0.82))
                    .frame(width: travel + thumb / 2, height: 6)
                Capsule().fill(.white)
                    .frame(width: thumb, height: 19)
                    .shadow(color: .black.opacity(0.16), radius: 2, y: 1)
                    .offset(x: travel)
            }
            .frame(width: width, height: geometry.size.height, alignment: .center)
        }
        .accessibilityHidden(true)
        .allowsHitTesting(false)
        .onReceive(AVAudioSession.sharedInstance().publisher(for: \.outputVolume)
            .receive(on: RunLoop.main)) { volume = $0 }
    }
}

struct VolumeRow: View {
    private let rowHeight: CGFloat = 40

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            speaker("speaker.fill", width: 10)
            ZStack {
                SystemVolume().frame(height: rowHeight).offset(y: 5)
                VolumeTrack()
            }.frame(height: rowHeight)
            speaker("speaker.wave.3.fill", width: 20)
        }
        .foregroundStyle(.white.opacity(0.72))
    }

    private func speaker(_ symbol: String, width: CGFloat) -> some View {
        Image(systemName: symbol)
            .resizable().scaledToFit()
            .frame(width: width, height: 14)
            .frame(height: rowHeight, alignment: .center)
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
