import PhotosUI
import SwiftData
import SwiftUI

struct ContentView: View {
    @StateObject private var viewModel = ScannerViewModel()
    @AppStorage("hasSeenOnboarding") private var hasSeenOnboarding = false
    @State private var showingCamera = false
    @State private var showingPrivacy = false
    @State private var scanTitle = ""
    @State private var scanNote = ""
    @Environment(\.modelContext) private var modelContext

    var body: some View {
        ZStack {
            AppTheme.background.ignoresSafeArea()
            TabView {
                NavigationStack {
                    ScanView(viewModel: viewModel, showingCamera: $showingCamera, showingPrivacy: $showingPrivacy, scanTitle: $scanTitle, scanNote: $scanNote)
                }
                .toolbarBackground(AppTheme.background, for: .navigationBar)
                .toolbarBackground(.visible, for: .navigationBar)
                .tabItem { Label("Scan", systemImage: "viewfinder") }
                NavigationStack { HistoryView() }
                    .toolbarBackground(AppTheme.background, for: .navigationBar)
                    .toolbarBackground(.visible, for: .navigationBar)
                    .tabItem { Label("History", systemImage: "clock.arrow.circlepath") }
            }
            .background(AppTheme.background)
        }
        .tint(AppTheme.primaryGreen)
        .fullScreenCover(isPresented: $showingCamera) { CameraCaptureView { viewModel.useCapturedPhoto($0) } }
        .fullScreenCover(isPresented: $showingPrivacy) { PrivacyCenterView() }
        .fullScreenCover(isPresented: Binding(get: { !hasSeenOnboarding }, set: { if !$0 { hasSeenOnboarding = true } })) {
            OnboardingView { hasSeenOnboarding = true }
        }
        .task { ScanHistoryStore.cleanUpOrphanedImages(in: modelContext) }
    }
}

private struct ScanView: View {
    @ObservedObject var viewModel: ScannerViewModel
    @Binding var showingCamera: Bool
    @Binding var showingPrivacy: Bool
    @Binding var scanTitle: String
    @Binding var scanNote: String
    @Environment(\.modelContext) private var modelContext
    @State private var saveError: AppError?

    var body: some View {
        GeometryReader { proxy in
            ScrollView {
                VStack(spacing: 18) {
                    header
                    if viewModel.state == .loadingPhoto {
                        loadingState
                    } else if let image = viewModel.image {
                        imagePreview(image)
                        scanActions
                        stateContent(image)
                    } else {
                        Spacer(minLength: 8)
                        emptyState
                        sourceActions
                        Spacer(minLength: 8)
                    }
                    privacyNote
                }
                .padding(.horizontal)
                .padding(.vertical, 12)
                .frame(minHeight: proxy.size.height, alignment: .top)
                .frame(maxWidth: 760)
                .frame(maxWidth: .infinity)
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
        .background(AppTheme.background.ignoresSafeArea())
        .navigationTitle("Object Scanner")
        .navigationBarTitleDisplayMode(.large)
        .toolbar { ToolbarItem(placement: .topBarTrailing) { Button { showingPrivacy = true } label: { Image(systemName: "lock.shield") }.accessibilityLabel("Privacy information") } }
        .onChange(of: viewModel.selectedItem) { _, _ in Task { @MainActor in await viewModel.loadSelectedPhoto() } }
        .onChange(of: viewModel.image == nil) { _, isEmpty in if isEmpty { scanTitle = ""; scanNote = "" } }
        .alert("Unable to Save Scan", isPresented: Binding(get: { saveError != nil }, set: { if !$0 { saveError = nil } })) {
            Button("OK", role: .cancel) { saveError = nil }
        } message: { Text(saveError?.localizedDescription ?? "Please try again.") }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 5) {
            Label("Private visual recognition", systemImage: "leaf.fill").font(.subheadline.weight(.semibold)).foregroundStyle(AppTheme.primaryGreen)
            Text("Scan objects with confidence.").font(.title2.bold()).foregroundStyle(AppTheme.text)
            Text("Your photo is processed and stored only on this device.").font(.subheadline).foregroundStyle(AppTheme.mutedText)
        }.frame(maxWidth: .infinity, alignment: .leading)
    }

    private var emptyState: some View {
        AppCard {
            VStack(spacing: 15) {
                Image(systemName: "viewfinder.circle.fill").font(.system(size: 62)).foregroundStyle(AppTheme.sage)
                Text("Ready to scan").font(.title3.bold()).foregroundStyle(AppTheme.text)
                Text("Choose a clear photo or take one now. Keep the object centered and use good lighting for the best result.").multilineTextAlignment(.center).font(.subheadline).foregroundStyle(AppTheme.mutedText)
            }.frame(maxWidth: .infinity).padding(.vertical, 18)
        }
    }

    private var loadingState: some View {
        AppCard {
            HStack(spacing: 14) {
                ProgressView().tint(AppTheme.primaryGreen)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Preparing photo").font(.headline).foregroundStyle(AppTheme.text)
                    Text("Optimizing it for on-device detection.").font(.subheadline).foregroundStyle(AppTheme.mutedText)
                }
            }.padding(.vertical, 12)
        }
    }

    private var sourceActions: some View {
        VStack(spacing: 10) {
            Button { showingCamera = true } label: { Label("Take Photo", systemImage: "camera.fill").frame(maxWidth: .infinity) }.buttonStyle(.borderedProminent).tint(AppTheme.primaryGreen).controlSize(.large)
            PhotosPicker(selection: $viewModel.selectedItem, matching: .images) { Label("Choose Photo", systemImage: "photo.on.rectangle").frame(maxWidth: .infinity) }.buttonStyle(.bordered).tint(AppTheme.primaryGreen).controlSize(.large)
        }
    }

    private func imagePreview(_ image: UIImage) -> some View {
        ZStack { Image(uiImage: image).resizable().scaledToFit(); BoundingBoxOverlay(detections: viewModel.detections, imageSize: image.size) }
            .frame(maxWidth: .infinity, minHeight: 230, maxHeight: 470)
            .background(AppTheme.surface, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(AppTheme.border, lineWidth: 1))
    }

    private var scanActions: some View {
        VStack(spacing: 10) {
            if viewModel.state != .results {
                Button { viewModel.scan() } label: { Label("Detect Objects", systemImage: "sparkles").frame(maxWidth: .infinity) }.buttonStyle(.borderedProminent).tint(AppTheme.primaryGreen).controlSize(.large).disabled(viewModel.state == .scanning)
            }
            PhotosPicker(selection: $viewModel.selectedItem, matching: .images) { Label("Choose Another Photo", systemImage: "photo").frame(maxWidth: .infinity) }.buttonStyle(.bordered).tint(AppTheme.primaryGreen)
        }
    }

    @ViewBuilder private func stateContent(_ image: UIImage) -> some View {
        switch viewModel.state {
        case .scanning: AppCard { ProgressView("Scanning on this device…").tint(AppTheme.primaryGreen).frame(maxWidth: .infinity).padding(.vertical, 8) }
        case .results: reviewCard(image)
        case .error(let error): AppCard { Label(error.localizedDescription, systemImage: "exclamationmark.triangle.fill").foregroundStyle(AppTheme.peach) }
        default: EmptyView()
        }
    }

    private func reviewCard(_ image: UIImage) -> some View {
        AppCard {
            VStack(alignment: .leading, spacing: 15) {
                Label("Review your scan", systemImage: "checkmark.seal.fill").font(.title3.bold()).foregroundStyle(AppTheme.text)
                Text("Remove incorrect detections, then save this private scan.").font(.subheadline).foregroundStyle(AppTheme.mutedText)
                TextField("Scan title (optional)", text: $scanTitle).textFieldStyle(.roundedBorder)
                TextField("Add a note (optional)", text: $scanNote, axis: .vertical).textFieldStyle(.roundedBorder).lineLimit(2...4)
                ForEach(viewModel.detections) { detection in
                    HStack { VStack(alignment: .leading) { Text(detection.label.capitalized).fontWeight(.semibold); Text(confidenceText(detection.confidence)).font(.caption).foregroundStyle(AppTheme.mutedText) }; Spacer(); Button(role: .destructive) { viewModel.removeDetection(detection) } label: { Image(systemName: "xmark.circle.fill") }.accessibilityLabel("Remove \(detection.label)") }.padding(.vertical, 3)
                }
                Button {
                    do {
                        try ScanHistoryStore.save(image: image, detections: viewModel.detections, title: scanTitle, note: scanNote, context: modelContext)
                        viewModel.reset()
                    } catch {
                        saveError = error as? AppError ?? .historySaveFailed
                    }
                } label: { Label("Save to History", systemImage: "tray.and.arrow.down.fill").frame(maxWidth: .infinity) }.buttonStyle(.borderedProminent).tint(AppTheme.primaryGreen).controlSize(.large)
            }
        }
    }

    private var privacyNote: some View { Button { showingPrivacy = true } label: { Label("Processed and stored only on this device.", systemImage: "lock.fill").font(.footnote.weight(.medium)).foregroundStyle(AppTheme.mutedText) }.padding(.top, 4) }
    private func confidenceText(_ confidence: Float) -> String { "\(confidence >= 0.75 ? "High" : confidence >= 0.5 ? "Medium" : "Low") confidence · \(Int(confidence * 100))%" }
}
