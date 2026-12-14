import AVFoundation
import SwiftUI

struct CameraCaptureView: View {
    @ObservedObject var templateSelection: TemplateSelectionStore
    let onUsePhoto: (UIImage) -> Void
    @Environment(\.dismiss) private var dismiss
    @StateObject private var camera = CameraService()
    @State private var capturedImage: UIImage?

    var body: some View {
        
        NavigationStack {
            
            Group {
#if targetEnvironment(simulator)
                simulatorCameraMessage
#else
                if let capturedImage {
                    
                    VStack(spacing: 20) {
                        Image(uiImage: capturedImage).resizable().scaledToFit().clipShape(RoundedRectangle(cornerRadius: 16))
                        
                        HStack {
                            Button("Retake") { self.capturedImage = nil; camera.start() }.buttonStyle(.bordered)
                            Button("Use Photo") { onUsePhoto(capturedImage); dismiss() }.buttonStyle(.borderedProminent)
                            
                        }
                    }.padding()
                } else {
                    cameraContent
                }
#endif
            }
            .navigationTitle("Take Photo")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
            .onAppear { camera.prepare() }
            .onDisappear { camera.stop() }
        }
    }

    @ViewBuilder private var cameraContent: some View {
        switch camera.availability {
        case .ready:
            ZStack(alignment: .bottom) {
                
                CameraPreview(session: camera.session).ignoresSafeArea(edges: .bottom)
                BoundingBoxOverlay(
                    detections: templateSelection.filters(camera.liveDetections),
                    imageSize: camera.liveFrameSize,
                    contentMode: .fill,
                    instructionForLabel: { templateSelection.instruction(for: $0) }
                )
                    .ignoresSafeArea(edges: .bottom)
                Button { camera.capture { capturedImage = $0 } } label: {
                    Group {
                        if camera.isCapturing { ProgressView().tint(.white) }
                        else { Image(systemName: "camera.circle.fill").font(.system(size: 72)) }
                    }
                    .frame(width: 72, height: 72)
                    .foregroundStyle(.white)
                }.disabled(camera.isCapturing).padding(.bottom, 32).accessibilityLabel(camera.isCapturing ? "Capturing photo" : "Capture photo")
            }.onAppear { camera.start() }
        case .denied:
            VStack(spacing: 16) {
                ContentUnavailableView("Camera Access Needed", systemImage: "camera.fill", description: Text("Enable camera access in Settings to take a photo."))
                Button("Open Settings") { guard let url = URL(string: UIApplication.openSettingsURLString) else { return }; UIApplication.shared.open(url) }
                    .buttonStyle(.borderedProminent)
            }
        case .unavailable:
            ContentUnavailableView("Camera Unavailable", systemImage: "camera.fill", description: Text("Choose a photo from your library instead."))
        case .failed:
            VStack(spacing: 16) {
                ContentUnavailableView("Camera Error", systemImage: "exclamationmark.triangle", description: Text("The camera could not capture a photo. Please try again."))
                Button("Try Again") { camera.prepare() }.buttonStyle(.borderedProminent)
            }
        case .checking:
            ProgressView("Preparing camera…")
        }
    }

    private var simulatorCameraMessage: some View {
        VStack(spacing: 16) {
            ContentUnavailableView("Camera Needs a Device", systemImage: "camera.fill", description: Text("The iOS Simulator has no device camera. Use Choose Photo to test scanning here, or run the app on an iPhone or iPad to take a photo."))
            Button("Back to Scanner") { dismiss() }.buttonStyle(.borderedProminent)
        }
        .padding()
    }
}

private struct CameraPreview: UIViewRepresentable {
    let session: AVCaptureSession
    func makeUIView(context: Context) -> PreviewView { let view = PreviewView(); view.previewLayer.session = session; return view }
    func updateUIView(_ uiView: PreviewView, context: Context) { uiView.previewLayer.session = session }
}

private final class PreviewView: UIView {
    override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
    var previewLayer: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
    override func layoutSubviews() { super.layoutSubviews(); previewLayer.videoGravity = .resizeAspectFill }
}
//
//#Preview{
//    CameraCaptureView()
//}
