import AVFoundation
import SwiftUI
import AppKit

/// Cermin kamera di notch. Kamera hanya menyala saat tab Cermin terlihat.
final class CameraMirror: ObservableObject {
    @Published var authorized: Bool? = nil
    let session = AVCaptureSession()
    private var configured = false
    private let queue = DispatchQueue(label: "notchisland.camera")

    func start() {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            authorized = true
            run()
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { [weak self] ok in
                DispatchQueue.main.async {
                    self?.authorized = ok
                    if ok { self?.run() }
                }
            }
        default:
            authorized = false
        }
    }

    private func run() {
        queue.async { [weak self] in
            guard let self else { return }
            if !self.configured {
                self.session.beginConfiguration()
                self.session.sessionPreset = .medium
                if let dev = AVCaptureDevice.default(for: .video),
                   let input = try? AVCaptureDeviceInput(device: dev),
                   self.session.canAddInput(input) {
                    self.session.addInput(input)
                }
                self.session.commitConfiguration()
                self.configured = true
            }
            if !self.session.isRunning { self.session.startRunning() }
        }
    }

    func stop() {
        queue.async { [weak self] in
            guard let self, self.session.isRunning else { return }
            self.session.stopRunning()
        }
    }
}

struct CameraPreview: NSViewRepresentable {
    let session: AVCaptureSession
    let mirrored: Bool

    func makeNSView(context: Context) -> NSView {
        let v = NSView()
        let layer = AVCaptureVideoPreviewLayer(session: session)
        layer.videoGravity = .resizeAspectFill
        v.layer = layer
        v.wantsLayer = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { Self.applyMirror(v, mirrored) }
        return v
    }

    func updateNSView(_ v: NSView, context: Context) { Self.applyMirror(v, mirrored) }

    private static func applyMirror(_ v: NSView, _ mirrored: Bool) {
        guard let l = v.layer as? AVCaptureVideoPreviewLayer, let c = l.connection else { return }
        c.automaticallyAdjustsVideoMirroring = false
        if c.isVideoMirroringSupported { c.isVideoMirrored = mirrored }
    }
}
