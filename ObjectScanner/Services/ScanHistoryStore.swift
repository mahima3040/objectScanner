import Foundation
import SwiftData
import UIKit

enum ScanHistoryStore {
    static let retentionLimit = 50

    static func save(image: UIImage, detections: [DetectedObject], title: String, note: String, context: ModelContext) throws {
        let id = UUID()
        let filename = try ImageStore.save(image, id: id)
        do {
            let data = try JSONEncoder().encode(detections.map(StoredDetection.init))
            context.insert(ScanRecord(id: id, title: title, note: note, imageFilename: filename, detectionsData: data))
            try context.save()
        } catch {
            context.rollback()
            ImageStore.delete(filename: filename)
            throw AppError.historySaveFailed
        }
        try? enforceRetention(in: context)
    }

    static func delete(_ record: ScanRecord, context: ModelContext) throws {
        context.delete(record)
        do { try context.save() }
        catch { context.rollback(); throw error }
        ImageStore.delete(filename: record.imageFilename)
    }

    static func deleteAll(_ records: [ScanRecord], context: ModelContext) throws {
        records.forEach { context.delete($0) }
        do { try context.save() }
        catch { context.rollback(); throw error }
        records.forEach { ImageStore.delete(filename: $0.imageFilename) }
    }

    static func enforceRetention(in context: ModelContext) throws {
        let descriptor = FetchDescriptor<ScanRecord>(sortBy: [SortDescriptor(\ScanRecord.createdAt, order: .reverse)])
        let records = try context.fetch(descriptor)
        let regularRecords = records.filter { !$0.isFavorite }
        guard regularRecords.count > retentionLimit else { return }
        for record in regularRecords.dropFirst(retentionLimit) {
            ImageStore.delete(filename: record.imageFilename)
            context.delete(record)
        }
        try context.save()
    }

    static func cleanUpOrphanedImages(in context: ModelContext) {
        let descriptor = FetchDescriptor<ScanRecord>()
        guard let records = try? context.fetch(descriptor) else { return }
        ImageStore.removeFiles(except: Set(records.map(\.imageFilename)))
    }
}

enum ImageStore {
    private static let directoryName = "ScanHistoryImages"

    static func image(filename: String) -> UIImage? {
        guard let data = try? Data(contentsOf: url(for: filename)) else { return nil }
        return UIImage(data: data)
    }

    static func fileURL(filename: String) -> URL? {
        let fileURL = url(for: filename)
        return FileManager.default.fileExists(atPath: fileURL.path) ? fileURL : nil
    }

    static func save(_ image: UIImage, id: UUID) throws -> String {
        let filename = "\(id.uuidString).jpg"
        let output = scaled(image, maximumDimension: 1600)
        guard let data = output.jpegData(compressionQuality: 0.76) else {
            throw AppError.invalidImage
        }
        let directory = try imagesDirectory()
        try data.write(to: directory.appendingPathComponent(filename), options: .atomic)
        return filename
    }

    static func delete(filename: String) {
        try? FileManager.default.removeItem(at: url(for: filename))
    }

    static func removeFiles(except filenames: Set<String>) {
        guard let directory = try? imagesDirectory(), let files = try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil) else { return }
        for file in files where !filenames.contains(file.lastPathComponent) {
            try? FileManager.default.removeItem(at: file)
        }
    }

    private static func url(for filename: String) -> URL {
        let root = (try? imagesDirectory()) ?? FileManager.default.temporaryDirectory
        return root.appendingPathComponent(filename)
    }

    private static func imagesDirectory() throws -> URL {
        let base = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
        let directory = base.appendingPathComponent(directoryName, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }

    private static func scaled(_ image: UIImage, maximumDimension: CGFloat) -> UIImage {
        let longest = max(image.size.width, image.size.height)
        guard longest > maximumDimension else { return image }
        let scale = maximumDimension / longest
        let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        return UIGraphicsImageRenderer(size: size).image { _ in image.draw(in: .init(origin: .zero, size: size)) }
    }
}
