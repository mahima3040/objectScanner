import Foundation
import SwiftData

@Model
final class ScanRecord {
    @Attribute(.unique) var id: UUID
    var createdAt: Date
    var title: String
    var note: String
    var isFavorite: Bool
    var imageFilename: String
    var detectionsData: Data

    init(
        id: UUID = UUID(),
        createdAt: Date = .now,
        title: String = "",
        note: String = "",
        isFavorite: Bool = false,
        imageFilename: String,
        detectionsData: Data
    ) {
        self.id = id
        self.createdAt = createdAt
        self.title = title
        self.note = note
        self.isFavorite = isFavorite
        self.imageFilename = imageFilename
        self.detectionsData = detectionsData
    }

    var detections: [StoredDetection] {
        (try? JSONDecoder().decode([StoredDetection].self, from: detectionsData)) ?? []
    }

    var displayTitle: String {
        title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Object scan" : title
    }
}

struct StoredDetection: Codable, Identifiable, Hashable {
    let id: UUID
    let label: String
    let confidence: Float
    let x: Double
    let y: Double
    let width: Double
    let height: Double

    init(_ object: DetectedObject) {
        id = object.id
        label = object.label
        confidence = object.confidence
        x = object.boundingBox.origin.x
        y = object.boundingBox.origin.y
        width = object.boundingBox.size.width
        height = object.boundingBox.size.height
    }

    var detectedObject: DetectedObject {
        DetectedObject(id: id, label: label, confidence: confidence,
                       boundingBox: .init(x: x, y: y, width: width, height: height))
    }
}
