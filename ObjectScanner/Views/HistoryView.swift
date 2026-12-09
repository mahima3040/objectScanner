import SwiftData
import SwiftUI

struct HistoryView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \ScanRecord.createdAt, order: .reverse) private var records: [ScanRecord]
    @State private var searchText = ""
    @State private var favoritesOnly = false
    @State private var showingClearConfirmation = false

    private var filteredRecords: [ScanRecord] {
        records.filter { record in
            let matches = searchText.isEmpty || record.displayTitle.localizedCaseInsensitiveContains(searchText) || record.note.localizedCaseInsensitiveContains(searchText) || record.detections.contains { $0.label.localizedCaseInsensitiveContains(searchText) }
            return matches && (!favoritesOnly || record.isFavorite)
        }
    }

    var body: some View {
        Group { if records.isEmpty { emptyHistory } else { historyList } }
            .background(AppTheme.background.ignoresSafeArea())
            .navigationTitle("History")
            .searchable(text: $searchText, prompt: "Search objects or notes")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button { favoritesOnly.toggle() } label: { Image(systemName: favoritesOnly ? "star.fill" : "star") }.tint(AppTheme.primaryGreen).accessibilityLabel("Show favorites only") }
                ToolbarItem(placement: .topBarTrailing) { Button("Clear", role: .destructive) { showingClearConfirmation = true } }
            }
            .confirmationDialog("Clear all scan history?", isPresented: $showingClearConfirmation, titleVisibility: .visible) {
                Button("Delete All Scans", role: .destructive) { try? ScanHistoryStore.deleteAll(records, context: modelContext) }
            } message: { Text("This removes every saved image and result from this device.") }
    }

    private var emptyHistory: some View { ContentUnavailableView("No saved scans", systemImage: "clock.arrow.circlepath", description: Text("Completed scans you save will appear here.")).foregroundStyle(AppTheme.mutedText) }

    private var historyList: some View {
        List {
            if filteredRecords.isEmpty { ContentUnavailableView.search }
            ForEach(filteredRecords) { record in
                NavigationLink { ScanDetailView(record: record) } label: { HistoryRow(record: record) }
                    .listRowBackground(AppTheme.surface)
                    .swipeActions(edge: .leading) { Button { record.isFavorite.toggle(); try? modelContext.save() } label: { Label(record.isFavorite ? "Unfavorite" : "Favorite", systemImage: record.isFavorite ? "star.slash" : "star") }.tint(AppTheme.sage) }
                    .swipeActions { Button(role: .destructive) { try? ScanHistoryStore.delete(record, context: modelContext) } label: { Label("Delete", systemImage: "trash") } }
            }
        }.listStyle(.plain).scrollContentBackground(.hidden)
    }
}

private struct HistoryRow: View {
    let record: ScanRecord
    var body: some View {
        HStack(spacing: 13) {
            HistoryThumbnail(filename: record.imageFilename)
            VStack(alignment: .leading, spacing: 5) {
                HStack { Text(record.displayTitle).font(.headline).foregroundStyle(AppTheme.text); if record.isFavorite { Image(systemName: "star.fill").font(.caption).foregroundStyle(AppTheme.peach) } }
                Text(record.detections.map(\.label.capitalized).uniqued().joined(separator: ", ")).lineLimit(1).font(.subheadline).foregroundStyle(AppTheme.mutedText)
                Text(record.createdAt, format: .dateTime.month(.abbreviated).day().hour().minute()).font(.caption).foregroundStyle(AppTheme.mutedText)
            }
        }.padding(.vertical, 4)
    }
}

private struct HistoryThumbnail: View {
    @StateObject private var loader: ThumbnailLoader

    init(filename: String) {
        _loader = StateObject(wrappedValue: ThumbnailLoader(filename: filename))
    }

    var body: some View {
        Group {
            if let image = loader.image {
                Image(uiImage: image).resizable().scaledToFill()
            } else {
                Image(systemName: "photo").font(.title2).foregroundStyle(AppTheme.mutedText)
            }
        }
        .frame(width: 68, height: 68)
        .background(AppTheme.mint.opacity(0.35), in: RoundedRectangle(cornerRadius: 14))
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .task { await loader.load() }
    }
}

@MainActor
private final class ThumbnailLoader: ObservableObject {
    private static let cache = NSCache<NSString, UIImage>()
    private let filename: String
    @Published private(set) var image: UIImage?

    init(filename: String) {
        self.filename = filename
        image = Self.cache.object(forKey: filename as NSString)
    }

    func load() async {
        guard image == nil, let url = ImageStore.fileURL(filename: filename) else { return }
        let data = await Task.detached(priority: .utility) { try? Data(contentsOf: url) }.value
        guard let data, let decoded = UIImage(data: data) else { return }
        Self.cache.setObject(decoded, forKey: filename as NSString)
        image = decoded
    }
}

private struct ScanDetailView: View {
    let record: ScanRecord
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                if let image = ImageStore.image(filename: record.imageFilename) {
                    ZStack { Image(uiImage: image).resizable().scaledToFit(); BoundingBoxOverlay(detections: record.detections.map(\.detectedObject), imageSize: image.size) }.clipShape(RoundedRectangle(cornerRadius: 22))
                }
                AppCard {
                    VStack(alignment: .leading, spacing: 10) {
                        Text(record.displayTitle).font(.title2.bold()).foregroundStyle(AppTheme.text)
                        Text(record.createdAt, format: .dateTime.year().month().day().hour().minute()).font(.subheadline).foregroundStyle(AppTheme.mutedText)
                        if !record.note.isEmpty { Text(record.note).foregroundStyle(AppTheme.text) }
                        Divider()
                        ForEach(record.detections.map(\.detectedObject).quantities, id: \.label) { item in Text("\(item.label.capitalized) × \(item.count)").foregroundStyle(AppTheme.text) }
                    }
                }
            }.padding()
        }
        .background(AppTheme.background.ignoresSafeArea())
        .navigationTitle("Scan Result")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if let image = ImageStore.image(filename: record.imageFilename), let fileURL = ImageStore.fileURL(filename: record.imageFilename) {
                ToolbarItem(placement: .topBarTrailing) {
                    ShareLink(item: fileURL, preview: SharePreview(record.displayTitle, image: Image(uiImage: image))) {
                        Image(systemName: "square.and.arrow.up")
                    }
                    .accessibilityLabel("Share scan")
                }
            }
        }
    }
}

private extension Array where Element == String {
    func uniqued() -> [String] { reduce(into: []) { result, element in if !result.contains(element) { result.append(element) } } }
}
