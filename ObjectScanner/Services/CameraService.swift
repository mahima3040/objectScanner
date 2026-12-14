import AVFoundation
import CoreImage
import UIKit

@MainActor
final class CameraService: NSObject, ObservableObject {
    enum Availability: Equatable { case checking, ready, denied, unavailable, failed }

    @Published private(set) var availability: Availability = .checking
    @Published private(set) var isCapturing = false
    @Published private(set) var liveDetections: [DetectedObject] = []
    @Published private(set) var liveFrameSize: CGSize = .zero
    // Accessed only on sessionQueue after setup; AVFoundation sessions are not Sendable.
    nonisolated(unsafe) let session = AVCaptureSession()
    nonisolated(unsafe) private let output = AVCapturePhotoOutput()
    nonisolated(unsafe) private let videoOutput = AVCaptureVideoDataOutput()
    private let sessionQueue = DispatchQueue(label: "ObjectScanner.camera.session")
    private let detectionQueue = DispatchQueue(label: "ObjectScanner.camera.detection", qos: .userInitiated)
    private let detector: any ObjectDetecting = ObjectDetectionService()
    private let ciContext = CIContext()
    nonisolated(unsafe) private var liveDetectionInFlight = false
    private var completion: ((UIImage) -> Void)?
    // Photo delegate callbacks run outside MainActor. A single capture is allowed at a time.
    nonisolated(unsafe) private var processedImage: UIImage?
    nonisolated(unsafe) private var photoProcessingFailed = false

    func prepare() {
        guard UIImagePickerController.isSourceTypeAvailable(.camera) else { availability = .unavailable; return }
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized: configureIfNeeded()
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
                Task { @MainActor in granted ? self?.configureIfNeeded() : self?.setDenied() }
            }
        case .denied, .restricted: availability = .denied
        @unknown default: availability = .failed
        }
    }

    func start() { sessionQueue.async { if !self.session.isRunning { self.session.startRunning() } } }
    func stop() {
        liveDetections = []
        liveFrameSize = .zero
        sessionQueue.async { if self.session.isRunning { self.session.stopRunning() } }
    }

    func capture(completion: @escaping (UIImage) -> Void) {
        self.completion = completion
        guard availability == .ready else { captureDidFail(); return }
        isCapturing = true
        sessionQueue.async { [weak self] in
            guard let self,
                  self.session.isRunning,
                  self.output.connection(with: .video)?.isEnabled == true else {
                Task { @MainActor in self?.captureDidFail() }
                return
            }
            let settings = AVCapturePhotoSettings()
            // Some camera formats only permit speed or balanced capture. Requesting `.quality`
            // above this output's advertised maximum throws an Objective-C exception.
            settings.photoQualityPrioritization = self.output.maxPhotoQualityPrioritization
            self.processedImage = nil
            self.photoProcessingFailed = false
            self.output.capturePhoto(with: settings, delegate: self)
        }
    }

    private func setDenied() { availability = .denied }
    private func configureIfNeeded() {
        sessionQueue.async { [weak self] in
            guard let self else { return }
            guard self.session.inputs.isEmpty else {
                if !self.session.isRunning { self.session.startRunning() }
                Task { @MainActor in self.availability = .ready }
                return
            }
            self.session.beginConfiguration()
            // Object detection does not need maximum-resolution stills; lower capture resolution
            // keeps memory use safe on devices with large camera sensors.
            self.session.sessionPreset = .high
            guard let device = AVCaptureDevice.default(for: .video),
                  let input = try? AVCaptureDeviceInput(device: device),
                  self.session.canAddInput(input),
                  self.session.canAddOutput(self.output),
                  self.session.canAddOutput(self.videoOutput) else {
                self.session.commitConfiguration()
                Task { @MainActor in self.availability = .unavailable }; return
            }
            self.session.addInput(input)
            self.session.addOutput(self.output)
            self.videoOutput.alwaysDiscardsLateVideoFrames = true
            self.videoOutput.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA]
            self.videoOutput.setSampleBufferDelegate(self, queue: self.detectionQueue)
            self.session.addOutput(self.videoOutput)
            if let connection = self.videoOutput.connection(with: .video), connection.isVideoRotationAngleSupported(90) {
                connection.videoRotationAngle = 90
            }
            self.session.commitConfiguration()
            self.session.startRunning()
            Task { @MainActor in self.availability = .ready }
        }
    }

    private func captureDidFail() {
        isCapturing = false
        availability = .failed
        completion = nil
    }
}

extension CameraService: AVCapturePhotoCaptureDelegate {
    nonisolated func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        guard error == nil,
              let data = photo.fileDataRepresentation(),
              let image = try? ImageProcessingService.prepareCameraPhotoData(data) else {
            self.photoProcessingFailed = true
            return
        }
        processedImage = image
    }

    nonisolated func photoOutput(_ output: AVCapturePhotoOutput, didFinishCaptureFor resolvedSettings: AVCaptureResolvedPhotoSettings, error: Error?) {
        let image = processedImage
        let didFail = photoProcessingFailed || error != nil || image == nil
        processedImage = nil
        photoProcessingFailed = false
        Task { @MainActor in
            self.stop()
            if didFail {
                self.captureDidFail()
            } else if let image {
                self.isCapturing = false
                self.completion?(image)
                self.completion = nil
            }
        }
    }
}

extension CameraService: AVCaptureVideoDataOutputSampleBufferDelegate {
    nonisolated func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        // This delegate runs on detectionQueue. Keep at most one model prediction active so
        // video frames never accumulate and the camera preview stays responsive.
        guard !liveDetectionInFlight,
              let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        liveDetectionInFlight = true

        let ciImage = CIImage(cvPixelBuffer: pixelBuffer)
        guard let cgImage = ciContext.createCGImage(ciImage, from: ciImage.extent) else {
            liveDetectionInFlight = false
            return
        }
        let frameSize = CGSize(width: cgImage.width, height: cgImage.height)
        let service = self
        let detector = detector
        let detectionQueue = detectionQueue

        Task.detached(priority: .userInitiated) { [service, detector, detectionQueue] in
            defer { detectionQueue.async { service.liveDetectionInFlight = false } }
            do {
                let detections = try await detector.detect(in: cgImage, minimumConfidence: 0.35)
                await service.publishLiveDetections(detections, frameSize: frameSize)
            } catch {
                // Live inference is best-effort. The preview and still-photo capture remain
                // usable even if a single frame or model prediction fails.
                await service.clearLiveDetections()
            }
        }
    }

    private func publishLiveDetections(_ detections: [DetectedObject], frameSize: CGSize) {
        guard !isCapturing else { return }
        liveFrameSize = frameSize
        liveDetections = detections
    }

    private func clearLiveDetections() {
        guard !isCapturing else { return }
        liveDetections = []
    }
}
