
import SwiftUI

// MARK: - Onboarding Page Model

private struct OnboardingPage {
    let title: String
    let icon: String
    let description: String
}

// MARK: - Onboarding View

struct OnboardingView: View {

    let finish: () -> Void

    @State private var page = 0

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    // MARK: - Onboarding Pages

    private let pages: [OnboardingPage] = [

        OnboardingPage(
            title: "Scan with confidence",
            icon: "viewfinder.circle.fill",
            description: "Take a photo or select one to identify everyday objects."
        ),

        OnboardingPage(
            title: "Your privacy stays here",
            icon: "lock.shield.fill",
            description: "Identify objects directly on your device without requiring an internet connection."
        ),

        OnboardingPage(
            title: "Build your private history",
            icon: "clock.arrow.circlepath",
            description: "Review results, add notes, favorite important scans, and find them later."
        )
    ]

    private var currentPage: OnboardingPage {
        pages[page]
    }

    private var isLastPage: Bool {
        page == pages.count - 1
    }

    // Supports light and dark mode
    private var accentColor: Color {
        colorScheme == .dark
            ? AppTheme.mint
            : AppTheme.primaryGreen
    }

    // MARK: - Main View

    var body: some View {

        VStack(spacing: 0) {

            headerView

            GeometryReader { geometry in

                ScrollView {

                    VStack(spacing: 32) {

                        illustrationView

                        informationView

                        pageIndicator
                    }
                    .padding(24)
                    .frame(maxWidth: .infinity)
                    .frame(minHeight: geometry.size.height)
                }
                .scrollBounceBehavior(.basedOnSize)
            }

            footerView
        }
        .frame(
            maxWidth: .infinity,
            maxHeight: .infinity
        )
        .background {
            AppTheme.background
                .ignoresSafeArea()
        }
    }

    // MARK: - Header

    private var headerView: some View {

        HStack {

            // Previous page button
            Button {
                changePage(to: page - 1)
            } label: {

                Image(systemName: "chevron.left")
                    .font(.headline)
                    .foregroundStyle(AppTheme.text)
                    .frame(width: 44, height: 44)
            }
            .opacity(page == 0 ? 0 : 1)
            .disabled(page == 0)
            .accessibilityHidden(page == 0)
            .accessibilityLabel("Previous page")

            Spacer()

            // Skip onboarding
            Button("Skip") {
                finish()
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(AppTheme.mutedText)
            .frame(minHeight: 44)
        }
        .padding(.horizontal, 24)
        .padding(.top, 12)
    }

    // MARK: - Illustration

    private var illustrationView: some View {

        ZStack {

            Circle()
                .fill(accentColor.opacity(0.08))
                .frame(width: 220, height: 220)

            Circle()
                .fill(accentColor.opacity(0.12))
                .frame(width: 170, height: 170)

            Image(systemName: currentPage.icon)
                .font(.system(size: 76))
                .foregroundStyle(accentColor)
        }
        .accessibilityHidden(true)
    }

    // MARK: - Title and Description

    private var informationView: some View {

        VStack(spacing: 16) {

            Text(currentPage.title)
                .font(.largeTitle.bold())
                .foregroundStyle(AppTheme.text)
                .multilineTextAlignment(.center)
                .accessibilityAddTraits(.isHeader)

            Text(currentPage.description)
                .font(.body)
                .foregroundStyle(AppTheme.mutedText)
                .multilineTextAlignment(.center)
                .lineSpacing(5)
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: - Page Indicator

    private var pageIndicator: some View {

        HStack(spacing: 8) {

            ForEach(pages.indices, id: \.self) { index in

                Capsule()
                    .fill(
                        index == page
                            ? accentColor
                            : AppTheme.border
                    )
                    .frame(
                        width: index == page ? 28 : 8,
                        height: 8
                    )
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Page \(page + 1) of \(pages.count)")
    }

    // MARK: - Footer

    private var footerView: some View {

        VStack(spacing: 16) {

            Button {

                if isLastPage {
                    finish()
                } else {
                    changePage(to: page + 1)
                }

            } label: {

                Text(isLastPage ? "Get Started" : "Continue")
                    .font(.headline)
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .padding(18)
                    .background(
                        AppTheme.primaryGreen,
                        in: RoundedRectangle(cornerRadius: 16)
                    )
                    .overlay(alignment: .trailing) {

                        Image(systemName: "arrow.right")
                            .foregroundStyle(.white)
                            .padding(.trailing, 16)
                            .accessibilityHidden(true)
                    }
            }
            .buttonStyle(.plain)

            Text("\(page + 1) of \(pages.count)")
                .font(.caption)
                .foregroundStyle(AppTheme.mutedText)
                .accessibilityHidden(true)
        }
        .padding(.horizontal, 24)
        .padding(.bottom, 16)
    }

    // MARK: - Page Navigation

    private func changePage(to newPage: Int) {

        // Prevent invalid array index crashes
        guard pages.indices.contains(newPage) else {
            return
        }

        withAnimation(
            reduceMotion ? nil : .easeInOut(duration: 0.25)
        ) {
            page = newPage
        }
    }
}

// MARK: - Privacy Center View

struct PrivacyCenterView: View {

    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme

    private var accentColor: Color {
        colorScheme == .dark
            ? AppTheme.mint
            : AppTheme.primaryGreen
    }

    var body: some View {

        NavigationStack {

            ScrollView {

                VStack(spacing: 24) {

                    headerView

                    AppCard {

                        VStack(alignment: .leading, spacing: 24) {

                            privacyRow(
                                icon: "cpu",
                                title: "On-device processing",
                                description: "Object detection runs directly on your device."
                            )

                            Divider()

                            privacyRow(
                                icon: "internaldrive",
                                title: "Local storage",
                                description: "Saved scans and notes are stored in the app's local storage."
                            )

                            Divider()

                            privacyRow(
                                icon: "wifi.slash",
                                title: "Offline scanning",
                                description: "Internet access is not required for object detection."
                            )

                            Divider()

                            privacyRow(
                                icon: "square.and.arrow.up",
                                title: "Controlled sharing",
                                description: "You decide when to share your photos and scan results."
                            )

                            Divider()

                            privacyRow(
                                icon: "icloud",
                                title: "Device backups",
                                description: "App data may be included in device backups, depending on your settings."
                            )
                        }
                    }
                }
                .padding(20)
            }
            .background {
                AppTheme.background
                    .ignoresSafeArea()
            }
            .navigationTitle("Privacy Center")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {

                ToolbarItem(placement: .confirmationAction) {

                    Button("Done") {
                        dismiss()
                    }
                    .fontWeight(.semibold)
                    .foregroundStyle(accentColor)
                }
            }
        }
    }

    // MARK: - Privacy Header

    private var headerView: some View {

        VStack(spacing: 16) {

            Image(systemName: "lock.shield.fill")
                .font(.system(size: 64))
                .foregroundStyle(accentColor)
                .accessibilityHidden(true)

            Text("Your data. Your control.")
                .font(.title.bold())
                .foregroundStyle(AppTheme.text)
                .multilineTextAlignment(.center)

            Text("Designed for private, offline object detection.")
                .font(.body)
                .foregroundStyle(AppTheme.mutedText)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 24)
    }

    // MARK: - Reusable Privacy Row

    private func privacyRow(
        icon: String,
        title: String,
        description: String
    ) -> some View {

        HStack(alignment: .top, spacing: 16) {

            Image(systemName: icon)
                .font(.system(size: 22))
                .foregroundStyle(accentColor)
                .frame(width: 32)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 6) {

                Text(title)
                    .font(.headline)
                    .foregroundStyle(AppTheme.text)

                Text(description)
                    .font(.subheadline)
                    .foregroundStyle(AppTheme.mutedText)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Onboarding Previews

#Preview("Onboarding - Light Mode") {

    OnboardingView {
        print("Onboarding completed")
    }
    .preferredColorScheme(.light)
}

#Preview("Onboarding - Dark Mode") {

    OnboardingView {
        print("Onboarding completed")
    }
    .preferredColorScheme(.dark)
}

// MARK: - Privacy Center Previews

#Preview("Privacy - Light Mode") {

    PrivacyCenterView()
        .preferredColorScheme(.light)
}

#Preview("Privacy - Dark Mode") {

    PrivacyCenterView()
        .preferredColorScheme(.dark)
}

// Requires iOS 17+, existing AppTheme and AppCard.
// Verify privacy statements against actual app behavior.
// Reviewed statically; not compiled in Xcode.
