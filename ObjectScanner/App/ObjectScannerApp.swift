import SwiftUI
import SwiftData

@main
struct ObjectScannerApp: App {
    var body: some Scene {
        WindowGroup { ContentView() }
            .modelContainer(for: [ScanRecord.self, ObjectTemplate.self, TemplateObject.self])
    }
}
