import PhotosUI
import SwiftData
import SwiftUI

struct ContentView: View {
    @StateObject private var viewModel = ScannerViewModel()
    @StateObject private var templateSelection = TemplateSelectionStore()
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
                    ScanView(viewModel: viewModel, templateSelection: templateSelection, showingCamera: $showingCamera, showingPrivacy: $showingPrivacy, scanTitle: $scanTitle, scanNote: $scanNote)
                }
                .toolbarBackground(AppTheme.background, for: .navigationBar)
                .toolbarBackground(.visible, for: .navigationBar)
                .tabItem { Label("Scan", systemImage: "viewfinder") }
                NavigationStack { HistoryView() }
                    .toolbarBackground(AppTheme.background, for: .navigationBar)
                    .toolbarBackground(.visible, for: .navigationBar)
                    .tabItem { Label("History", systemImage: "clock.arrow.circlepath") }
                NavigationStack { TemplatesView(selection: templateSelection) }
                    .toolbarBackground(AppTheme.background, for: .navigationBar)
                    .toolbarBackground(.visible, for: .navigationBar)
                    .tabItem { Label("Templates", systemImage: "square.stack.3d.up") }
            }
            .background(AppTheme.background)
        }
        .tint(AppTheme.primaryGreen)
        .fullScreenCover(isPresented: $showingCamera) { CameraCaptureView(templateSelection: templateSelection) { viewModel.useCapturedPhoto($0) } }
        .fullScreenCover(isPresented: $showingPrivacy) { PrivacyCenterView() }
        .fullScreenCover(isPresented: Binding(get: { !hasSeenOnboarding }, set: { if !$0 { hasSeenOnboarding = true } })) {
            OnboardingView { hasSeenOnboarding = true }
        }
        .task { ScanHistoryStore.cleanUpOrphanedImages(in: modelContext) }
    }
}

private struct TemplatesView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \ObjectTemplate.updatedAt, order: .reverse) private var templates: [ObjectTemplate]
    @ObservedObject var selection: TemplateSelectionStore
    @State private var showingNewTemplate = false
    @State private var editingTemplate: ObjectTemplate?

    var body: some View {
        Group {
            if templates.isEmpty {
                ContentUnavailableView("No templates", systemImage: "square.stack.3d.up", description: Text("Create a template to focus detection on specific objects and instructions."))
            } else {
                List {
                    Section {
                        Button {
                            selection.selectedTemplate = nil
                        } label: {
                            HStack { Label("All detected objects", systemImage: "viewfinder"); Spacer(); if selection.selectedTemplate == nil { Image(systemName: "checkmark").foregroundStyle(AppTheme.primaryGreen) } }
                        }
                    } header: { Text("Active detection") }
                    Section("Saved templates") {
                        ForEach(templates) { template in
                            HStack {
                                Button { selection.selectedTemplate = template } label: {
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(template.name).font(.headline)
                                        Text(template.objects.sorted { $0.position < $1.position }.map(\.label.capitalized).joined(separator: ", ")).lineLimit(1).font(.subheadline).foregroundStyle(AppTheme.mutedText)
                                    }
                                    Spacer()
                                    if selection.selectedTemplate?.id == template.id { Image(systemName: "checkmark.circle.fill").foregroundStyle(AppTheme.primaryGreen) }
                                }.buttonStyle(.plain)
                                Button { editingTemplate = template } label: { Image(systemName: "pencil") }.buttonStyle(.borderless).accessibilityLabel("Edit \(template.name)")
                            }
                            .swipeActions { Button(role: .destructive) { delete(template) } label: { Label("Delete", systemImage: "trash") } }
                        }
                    }
                }
                .listStyle(.insetGrouped)
            }
        }
        .background(AppTheme.background.ignoresSafeArea())
        .navigationTitle("Templates")
        .toolbar { ToolbarItem(placement: .topBarTrailing) { Button { showingNewTemplate = true } label: { Image(systemName: "plus") }.accessibilityLabel("Create template") } }
        .sheet(isPresented: $showingNewTemplate) { TemplateEditor(template: nil) }
        .sheet(item: $editingTemplate) { TemplateEditor(template: $0) }
    }

    private func delete(_ template: ObjectTemplate) {
        if selection.selectedTemplate?.id == template.id { selection.selectedTemplate = nil }
        modelContext.delete(template)
        try? modelContext.save()
    }
}

private struct TemplateEditor: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    let template: ObjectTemplate?
    @State private var name: String
    @State private var entries: [TemplateDraftObject]
    @State private var showingValidation = false

    init(template: ObjectTemplate?) {
        self.template = template
        _name = State(initialValue: template?.name ?? "")
        _entries = State(initialValue: template?.objects.sorted { $0.position < $1.position }.map { TemplateDraftObject(id: $0.id, label: $0.label, instruction: $0.instruction) } ?? [])
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Template") { TextField("Template name", text: $name) }
                Section("Objects and instructions") {
                    ForEach($entries) { $entry in
                        VStack(alignment: .leading, spacing: 8) {
                            Picker("Object", selection: $entry.label) {
                                ForEach(ObjectDetectionService.supportedLabels, id: \.self) { Text($0.capitalized).tag($0) }
                            }
                            TextField("Instruction", text: $entry.instruction, axis: .vertical).lineLimit(1...3)
                        }
                    }
                    .onDelete { entries.remove(atOffsets: $0) }
                    Button { entries.append(TemplateDraftObject(label: ObjectDetectionService.supportedLabels[0], instruction: "")) } label: { Label("Add Object", systemImage: "plus.circle.fill") }
                }
            }
            .navigationTitle(template == nil ? "New Template" : "Edit Template")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Save") { save() } }
            }
            .alert("Add a template name, at least one object, and an instruction for every object.", isPresented: $showingValidation) { Button("OK", role: .cancel) {} }
        }
    }

    private func save() {
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedName.isEmpty, !entries.isEmpty, entries.allSatisfy({ !$0.instruction.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) else {
            showingValidation = true
            return
        }
        let target = template ?? ObjectTemplate(name: trimmedName)
        if template == nil { modelContext.insert(target) }
        target.name = trimmedName
        target.updatedAt = .now
        for object in target.objects { modelContext.delete(object) }
        target.objects = entries.enumerated().map { index, entry in
            let object = TemplateObject(label: entry.label, instruction: entry.instruction.trimmingCharacters(in: .whitespacesAndNewlines), position: index, template: target)
            modelContext.insert(object)
            return object
        }
        try? modelContext.save()
        dismiss()
    }
}

private struct TemplateDraftObject: Identifiable {
    let id: UUID
    var label: String
    var instruction: String

    init(id: UUID = UUID(), label: String, instruction: String) {
        self.id = id
        self.label = label
        self.instruction = instruction
    }
}

private struct ScanView: View {
    @ObservedObject var viewModel: ScannerViewModel
    @ObservedObject var templateSelection: TemplateSelectionStore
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
        ZStack {
            Image(uiImage: image).resizable().scaledToFit()
            BoundingBoxOverlay(
                detections: viewModel.detections,
                imageSize: image.size,
                instructionForLabel: { templateSelection.instruction(for: $0) }
            )
        }
            .frame(maxWidth: .infinity, minHeight: 230, maxHeight: 470)
            .background(AppTheme.surface, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(AppTheme.border, lineWidth: 1))
    }

    private var scanActions: some View {
        VStack(spacing: 10) {
            if viewModel.state != .results {
                Button { viewModel.scan(template: templateSelection.selectedTemplate) } label: { Label("Detect Objects", systemImage: "sparkles").frame(maxWidth: .infinity) }.buttonStyle(.borderedProminent).tint(AppTheme.primaryGreen).controlSize(.large).disabled(viewModel.state == .scanning)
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
                    HStack { VStack(alignment: .leading) { Text(detection.label.capitalized).fontWeight(.semibold); Text(confidenceText(detection.confidence)).font(.caption).foregroundStyle(AppTheme.mutedText); if let instruction = templateSelection.instruction(for: detection.label) { Text(instruction).font(.subheadline).foregroundStyle(AppTheme.text) } }; Spacer(); Button(role: .destructive) { viewModel.removeDetection(detection) } label: { Image(systemName: "xmark.circle.fill") }.accessibilityLabel("Remove \(detection.label)") }.padding(.vertical, 3)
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
