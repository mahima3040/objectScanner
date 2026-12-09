import CoreGraphics
import Foundation

struct DetectedObject: Identifiable, Hashable, Sendable {
    let id: UUID
    let label: String
    let confidence: Float
    /// Vision normalized coordinates: origin is lower-left.
    let boundingBox: CGRect

    init(id: UUID = UUID(), label: String, confidence: Float, boundingBox: CGRect) {
        self.id = id
        self.label = label
        self.confidence = confidence
        self.boundingBox = boundingBox
    }
}

extension Array where Element == DetectedObject {
    var quantities: [(label: String, count: Int)] {
        Dictionary(grouping: self, by: \.label)
            .map { (label: $0.key, count: $0.value.count) }
            .sorted { $0.label.localizedCaseInsensitiveCompare($1.label) == .orderedAscending }
    }
}
