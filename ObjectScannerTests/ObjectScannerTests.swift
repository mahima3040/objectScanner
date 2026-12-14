import XCTest
@testable import ObjectScanner

final class ObjectScannerTests: XCTestCase {
    func testQuantitiesGroupsSameLabels() {
        let objects = [DetectedObject(label: "cup", confidence: 0.9, boundingBox: .zero), DetectedObject(label: "cup", confidence: 0.8, boundingBox: .zero), DetectedObject(label: "chair", confidence: 0.7, boundingBox: .zero)]
        XCTAssertEqual(objects.quantities.map(\.count), [1, 2])
    }
    @MainActor
    func testAspectFitCentersImage() {
        let rect = BoundingBoxOverlay.aspectFitRect(imageSize: CGSize(width: 400, height: 200), in: CGSize(width: 200, height: 200))
        XCTAssertEqual(rect, CGRect(x: 0, y: 50, width: 200, height: 100))
    }

    @MainActor
    func testAspectFillCropsImageToCameraPreview() {
        let rect = BoundingBoxOverlay.aspectFillRect(imageSize: CGSize(width: 200, height: 400), in: CGSize(width: 200, height: 200))
        XCTAssertEqual(rect, CGRect(x: 0, y: -100, width: 200, height: 400))
    }

    func testStoredDetectionRoundTripsToDetectedObject() {
        let original = DetectedObject(label: "bottle", confidence: 0.82, boundingBox: CGRect(x: 0.2, y: 0.3, width: 0.4, height: 0.5))
        let restored = StoredDetection(original).detectedObject
        XCTAssertEqual(restored.id, original.id)
        XCTAssertEqual(restored.label, original.label)
        XCTAssertEqual(restored.confidence, original.confidence)
        XCTAssertEqual(restored.boundingBox, original.boundingBox)
    }

    func testScanRecordUsesFallbackTitleAndDecodesResults() throws {
        let object = DetectedObject(label: "chair", confidence: 0.76, boundingBox: .zero)
        let data = try JSONEncoder().encode([StoredDetection(object)])
        let record = ScanRecord(title: "   ", imageFilename: "scan.jpg", detectionsData: data)
        XCTAssertEqual(record.displayTitle, "Object scan")
        XCTAssertEqual(record.detections.map(\.label), ["chair"])
    }

    func testHistorySaveErrorHasHelpfulMessage() {
        XCTAssertEqual(AppError.historySaveFailed.errorDescription, "This scan could not be saved. Please try again.")
    }

    @MainActor
    func testSelectedTemplateFiltersObjectsAndFindsInstruction() {
        let template = ObjectTemplate(name: "Daily Tasks")
        let bottle = TemplateObject(label: "bottle", instruction: "Pick up the bottle.", position: 0, template: template)
        template.objects = [bottle]
        let selection = TemplateSelectionStore()
        selection.selectedTemplate = template
        let detections = [
            DetectedObject(label: "bottle", confidence: 0.8, boundingBox: .zero),
            DetectedObject(label: "chair", confidence: 0.9, boundingBox: .zero)
        ]

        XCTAssertEqual(selection.filters(detections).map(\.label), ["bottle"])
        XCTAssertEqual(selection.instruction(for: "bottle"), "Pick up the bottle.")
    }
}
