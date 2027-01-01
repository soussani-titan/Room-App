import PDFKit
import QuickLook
import SDCore
import SDExport
import SwiftUI

/// Makes the files, shows them, and hands them on.
struct ExportResultView: View {
    let project: Project
    let plan: ExportPlan
    @Environment(AppModel.self) private var model
    @State private var job = ExportJob()
    @State private var attempt = 0
    @State private var shown: URL?

    var body: some View {
        Group {
            switch job.state {
            case .working:
                ProgressView(value: job.progress) { Text("Creating…") }
                    .padding(40)
                    .frame(maxHeight: .infinity)
            case .failed:
                ContentUnavailableView {
                    Label("The export could not be created.", systemImage: "exclamationmark.triangle")
                } description: {
                    Text("Free up some storage and try again.")
                } actions: {
                    Button("Try Again") { attempt += 1 }
                }
            case .finished(let urls): result(urls)
            }
        }
        .navigationTitle("Preview")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: attempt) {
            if case .finished = job.state { return }  // Coming back from a preview.
            await job.run(project, plan) { await model.exportFile(of: project) }
        }
        .quickLookPreview($shown)
        .sensoryFeedback(.success, trigger: isFinished) { $1 }
    }

    private var isFinished: Bool { if case .finished = job.state { true } else { false } }

    private func result(_ urls: [URL]) -> some View {
        let document = urls.first { $0.pathExtension == "pdf" }
        return VStack(spacing: 0) {
            if let document { DocumentView(url: document) }
            if urls.count > 1 || document == nil {
                List(urls, id: \.self) { url in FileRow(url: url) { shown = url } }
                    .listStyle(.plain)
                    .frame(maxHeight: document == nil ? .infinity : 190)
            }
        }
        .safeAreaInset(edge: .bottom) {
            ShareLink(items: urls) {
                Label("Share", systemImage: "square.and.arrow.up").frame(maxWidth: .infinity)
            }
            .buttonStyle(.glassProminent)
            .controlSize(.large)
            .padding()
        }
    }
}

private struct FileRow: View {
    let url: URL
    let onShow: () -> Void

    private var canPreview: Bool { QLPreviewController.canPreview(url as NSURL) }

    var body: some View {
        Button(action: onShow) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(url.lastPathComponent).foregroundStyle(Color.primary)
                    if let size = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize {
                        Text(Int64(size), format: .byteCount(style: .file)).font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer()
                if canPreview { Image(systemName: "eye").foregroundStyle(.tint) }
            }
        }
        .disabled(!canPreview)
        .accessibilityHint(canPreview ? Text("Shows the file") : Text("Opens in other apps"))
    }
}

private struct DocumentView: UIViewRepresentable {
    let url: URL

    func makeUIView(context: Context) -> PDFView {
        let view = PDFView()
        view.autoScales = true
        view.displayMode = .singlePageContinuous
        view.backgroundColor = .secondarySystemBackground
        view.document = PDFDocument(url: url)
        view.accessibilityIdentifier = "document"
        return view
    }

    func updateUIView(_ view: PDFView, context: Context) {}
}
