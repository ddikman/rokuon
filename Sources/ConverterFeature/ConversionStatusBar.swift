import DesignSystem
import SwiftUI

/// The strip above the footer that shows a conversion while it runs and what came of it afterwards. It shows nothing
/// when there is nothing to show.
///
/// "Show in Finder" does not open Finder itself: it hands the converted files to `onReveal`, and whoever composes the
/// app does the rest.
public struct ConversionStatusBar: View {
    private let model: ConverterModel
    private let onReveal: ([URL]) -> Void

    public init(model: ConverterModel, onReveal: @escaping ([URL]) -> Void) {
        self.model = model
        self.onReveal = onReveal
    }

    public var body: some View {
        switch model.status {
        case .idle:
            EmptyView()
        case .running(let progress):
            Strip {
                RunningContent(progress: progress, onCancel: model.cancel)
            }
        case .finished(let summary):
            Strip {
                FinishedContent(summary: summary, onReveal: onReveal, onDismiss: model.dismiss)
            }
        }
    }
}

// MARK: - The strip

/// The frame the strip's content sits in: the full width, a hairline on top, the window's own background.
private struct Strip<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        content
            .padding(.horizontal, Theme.Spacing.l)
            .padding(.vertical, Theme.Spacing.m)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.Palette.background)
            .overlay(alignment: .top) { Hairline() }
            .accessibilityElement(children: .contain)
    }
}

// MARK: - Running

private struct RunningContent: View {
    let progress: ConverterModel.Progress
    let onCancel: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.s) {
            HStack(spacing: Theme.Spacing.m) {
                Text("Converting \(progress.index) of \(progress.total) — \(progress.fileName)")
                    .rokuonText(.caption, color: Theme.Palette.textSecondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Spacer(minLength: 0)
                CircleIconButton(systemImage: "xmark", label: "Cancel conversion", size: .small, action: onCancel)
            }
            ProgressCapsule(fraction: progress.fraction)
        }
    }
}

// MARK: - Finished

private struct FinishedContent: View {
    let summary: ConverterModel.Summary
    let onReveal: ([URL]) -> Void
    let onDismiss: () -> Void
    @State private var showsDetails = false

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.s) {
            VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
                HStack(spacing: Theme.Spacing.m) {
                    Text(summary.headline)
                        .rokuonText(.bodyStrong)
                        .lineLimit(1)
                    Spacer(minLength: 0)
                    CircleIconButton(systemImage: "xmark", label: "Dismiss", size: .small, action: onDismiss)
                }
                if let note = summary.note {
                    Text(note)
                        .rokuonText(.caption, color: Theme.Palette.textMuted)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            if !summary.converted.isEmpty || !summary.failures.isEmpty {
                HStack(spacing: Theme.Spacing.s) {
                    if !summary.converted.isEmpty {
                        PillButton("Show in Finder", kind: .secondary) {
                            onReveal(summary.converted)
                        }
                    }
                    if !summary.failures.isEmpty {
                        PillButton("Details", kind: .secondary) {
                            showsDetails.toggle()
                        }
                        .popover(isPresented: $showsDetails) {
                            FailureList(failures: summary.failures)
                        }
                    }
                }
            }
        }
    }
}

/// The files that could not be converted, one line each: the reason alone, because every reason already names its file
/// (`Couldn't open take 2.mp3.`). Putting the name in front of it would print it twice.
private struct FailureList: View {
    let failures: [ConverterModel.Failure]

    /// The popover is as wide as a short sentence needs, and scrolls past this height when many files failed.
    private static let width: CGFloat = 320
    private static let maximumHeight: CGFloat = 240

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Spacing.s) {
                // Offsets, not the failures' own ids: the same file can be in a request twice and fail twice.
                ForEach(Array(failures.enumerated()), id: \.offset) { _, failure in
                    Text(failure.reason)
                        .rokuonText(.body, color: Theme.Palette.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(Theme.Spacing.l)
        }
        .frame(width: Self.width)
        .frame(maxHeight: Self.maximumHeight)
        .background(Theme.Palette.background)
    }
}
