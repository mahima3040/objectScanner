import Foundation
import SwiftData
import SwiftUI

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

@Model
final class ObjectTemplate {
    @Attribute(.unique) var id: UUID
    var name: String
    var createdAt: Date
    var updatedAt: Date
    @Relationship(deleteRule: .cascade, inverse: \TemplateObject.template) var objects: [TemplateObject]

    init(id: UUID = UUID(), name: String, createdAt: Date = .now, updatedAt: Date = .now, objects: [TemplateObject] = []) {
        self.id = id
        self.name = name
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.objects = objects
    }

    func instruction(for label: String) -> String? {
        objects.first { $0.label.caseInsensitiveCompare(label) == .orderedSame }?.instruction
    }
}

@Model
final class TemplateObject {
    @Attribute(.unique) var id: UUID
    var label: String
    var instruction: String
    var position: Int
    var template: ObjectTemplate?

    init(id: UUID = UUID(), label: String, instruction: String, position: Int, template: ObjectTemplate? = nil) {
        self.id = id
        self.label = label
        self.instruction = instruction
        self.position = position
        self.template = template
    }
}

@MainActor
final class TemplateSelectionStore: ObservableObject {
    @Published var selectedTemplate: ObjectTemplate?

    func instruction(for label: String) -> String? {
        selectedTemplate?.instruction(for: label)
    }

    func filters(_ detections: [DetectedObject]) -> [DetectedObject] {
        guard let selectedTemplate else { return detections }
        let labels = Set(selectedTemplate.objects.map { $0.label.lowercased() })
        return detections.filter { labels.contains($0.label.lowercased()) }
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
