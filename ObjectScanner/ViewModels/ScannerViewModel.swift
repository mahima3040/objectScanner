import PhotosUI
import SwiftUI

@MainActor
final class ScannerViewModel: ObservableObject {
    enum State: Equatable { case idle, loadingPhoto, ready, scanning, results, error(AppError) }

    @Published var selectedItem: PhotosPickerItem?
    @Published private(set) var image: UIImage?
    @Published private(set) var detections: [DetectedObject] = []
    @Published private(set) var state: State = .idle
    @Published var minimumConfidence: Float = 0.35
    private let detector: any ObjectDetecting
    private var scanTask: Task<Void, Never>?

    init(detector: any ObjectDetecting = ObjectDetectionService()) { self.detector = detector }

    func loadSelectedPhoto() async {
        guard let selectedItem else { return }
        state = .loadingPhoto
        do {
            guard let data = try await selectedItem.loadTransferable(type: Data.self), let image = UIImage(data: data) else { throw AppError.invalidImage }
            setImage(image)
        } catch { state = .error(.invalidImage) }
    }

    func useCapturedPhoto(_ image: UIImage) { setImage(image) }

    private func setImage(_ rawImage: UIImage) {
        state = .loadingPhoto
        do {
            image = try ImageProcessingService.prepare(rawImage)
            detections = []
            state = .ready
        } catch let error as AppError { state = .error(error) }
        catch { state = .error(.invalidImage) }
    }

    func scan(template: ObjectTemplate? = nil) {
        guard let image else { state = .error(.invalidImage); return }
        guard scanTask == nil else { state = .error(.alreadyScanning); return }
        let templateLabels = template.map { Set($0.objects.map { $0.label.lowercased() }) }
        state = .scanning
        scanTask = Task { [weak self, detector] in
            defer { self?.scanTask = nil }
            do {
                let objects = try await detector.detect(in: image, minimumConfidence: self?.minimumConfidence ?? 0.35)
                guard !Task.isCancelled else { return }
                let filtered = templateLabels.map { labels in
                    objects.filter { labels.contains($0.label.lowercased()) }
                } ?? objects
                self?.detections = filtered
                self?.state = filtered.isEmpty ? .error(.noObjectsFound) : .results
            } catch let error as AppError { self?.state = .error(error) }
            catch { self?.state = .error(.detectionFailed) }
        }
    }

    func removeDetection(_ detection: DetectedObject) {
        detections.removeAll { $0.id == detection.id }
        if detections.isEmpty { state = .error(.noObjectsFound) }
    }

    func reset() { scanTask?.cancel(); scanTask = nil; selectedItem = nil; image = nil; detections = []; state = .idle }
}
