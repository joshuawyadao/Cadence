#if os(iOS)
import AVFoundation
import SwiftUI

/// Scans a pairing code only while the user has this sheet open.
struct PairingScanner: View {
    let onCode: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var cameraState: CameraState = .checking

    private enum CameraState {
        case checking, ready, denied, unavailable
    }

    var body: some View {
        NavigationStack {
            Group {
                switch cameraState {
                case .checking:
                    ProgressView("Checking camera…")
                case .ready:
                    ScannerCamera(onCode: { code in
                        onCode(code)
                        dismiss()
                    }, onUnavailable: { cameraState = .unavailable })
                    .ignoresSafeArea(edges: .bottom)
                    .accessibilityLabel("Camera scanning for Saturday pairing code")
                case .denied:
                    ContentUnavailableView(
                        "Camera access needed",
                        systemImage: "camera.fill",
                        description: Text("Allow Saturday to use the camera in Settings, or paste the pairing code instead.")
                    )
                case .unavailable:
                    ContentUnavailableView(
                        "Camera unavailable",
                        systemImage: "camera.fill",
                        description: Text("Paste the pairing code instead.")
                    )
                }
            }
            .navigationTitle("Scan pairing code")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
        .task {
            guard AVCaptureDevice.default(for: .video) != nil else {
                cameraState = .unavailable
                return
            }
            switch AVCaptureDevice.authorizationStatus(for: .video) {
            case .authorized:
                cameraState = .ready
            case .notDetermined:
                cameraState = await AVCaptureDevice.requestAccess(for: .video) ? .ready : .denied
            case .denied, .restricted:
                cameraState = .denied
            @unknown default:
                cameraState = .unavailable
            }
        }
    }
}

private struct ScannerCamera: UIViewControllerRepresentable {
    let onCode: (String) -> Void
    let onUnavailable: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(onCode: onCode, onUnavailable: onUnavailable)
    }

    func makeUIViewController(context: Context) -> CameraViewController {
        let controller = CameraViewController()
        context.coordinator.start(in: controller)
        return controller
    }

    func updateUIViewController(_ controller: CameraViewController, context: Context) {}

    static func dismantleUIViewController(_ controller: CameraViewController, coordinator: Coordinator) {
        coordinator.stop()
    }

    final class CameraViewController: UIViewController {
        let preview = AVCaptureVideoPreviewLayer()

        override func viewDidLoad() {
            super.viewDidLoad()
            view.backgroundColor = .black
            preview.videoGravity = .resizeAspectFill
            view.layer.addSublayer(preview)
        }

        override func viewDidLayoutSubviews() {
            super.viewDidLayoutSubviews()
            preview.frame = view.bounds
        }
    }

    final class Coordinator: NSObject, AVCaptureMetadataOutputObjectsDelegate {
        private let onCode: (String) -> Void
        private let onUnavailable: () -> Void
        private let queue = DispatchQueue(label: "Saturday.pairing.camera")
        private let session = AVCaptureSession()
        private var delivered = false

        init(onCode: @escaping (String) -> Void, onUnavailable: @escaping () -> Void) {
            self.onCode = onCode
            self.onUnavailable = onUnavailable
        }

        func start(in controller: CameraViewController) {
            controller.preview.session = session
            queue.async { [weak self] in
                guard let self, let camera = AVCaptureDevice.default(for: .video),
                      let input = try? AVCaptureDeviceInput(device: camera),
                      self.session.canAddInput(input) else {
                    DispatchQueue.main.async { self?.onUnavailable() }
                    return
                }
                self.session.beginConfiguration()
                self.session.addInput(input)
                let output = AVCaptureMetadataOutput()
                guard self.session.canAddOutput(output) else {
                    self.session.commitConfiguration()
                    DispatchQueue.main.async { self.onUnavailable() }
                    return
                }
                self.session.addOutput(output)
                output.setMetadataObjectsDelegate(self, queue: .main)
                output.metadataObjectTypes = [.qr]
                self.session.commitConfiguration()
                self.session.startRunning()
            }
        }

        func stop() {
            queue.async { [session] in
                if session.isRunning { session.stopRunning() }
            }
        }

        func metadataOutput(_ output: AVCaptureMetadataOutput,
                            didOutput metadataObjects: [AVMetadataObject],
                            from connection: AVCaptureConnection) {
            guard !delivered,
                  let code = metadataObjects.compactMap({ ($0 as? AVMetadataMachineReadableCodeObject)?.stringValue }).first
            else { return }
            delivered = true
            stop()
            onCode(code)
        }
    }
}
#endif
