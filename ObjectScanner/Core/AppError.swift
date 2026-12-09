import Foundation

enum AppError: LocalizedError, Equatable {
    case modelMissing
    case modelLoadFailed
    case invalidImage
    case detectionFailed
    case noObjectsFound
    case alreadyScanning
    case cameraUnavailable
    case cameraPermissionDenied
    case unsupportedModelOutput
    case historySaveFailed

    var errorDescription: String? {
        switch self {
        case .modelMissing: "The bundled YOLO11n Core ML model is missing. Add YOLO11n.mlpackage to the Xcode target."
        case .modelLoadFailed: "The object detection model could not be loaded."
        case .invalidImage: "This photo could not be opened. Please choose another image."
        case .detectionFailed: "Object detection could not finish. Please try again."
        case .noObjectsFound: "No supported objects were found in this photo."
        case .alreadyScanning: "A scan is already in progress."
        case .cameraUnavailable: "This device does not have an available camera."
        case .cameraPermissionDenied: "Camera access is turned off. Enable it in Settings to take a photo."
        case .unsupportedModelOutput: "The bundled model did not return supported object detections."
        case .historySaveFailed: "This scan could not be saved. Please try again."
        }
    }
}
