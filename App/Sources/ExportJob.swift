import Foundation
import SDCore
import SDDiagnostics
import SDExport
import SDParametric
import SDPhoto
import SDPlatformExport
import SDRender
import UIKit

/// Makes the files of one export in the background.
@MainActor @Observable
final class ExportJob {
    enum State {
        case working
        case finished([URL])
        case failed
    }

    private(set) var state = State.working
    /// From 0 to 1.
    private(set) var progress = 0.0

    /// - Parameter projectFile: makes the project's own file, which only the store can do.
    func run(_ project: Project, _ plan: ExportPlan, projectFile: () async -> URL?) async {
        state = .working
        progress = 0
        let start = Date.now
        do {
            let folder = try Self.emptyFolder()
            let parts = plan.parts(for: project)
            let imprint = DocumentLayout.Imprint(
                date: Date.now.formatted(date: .long, time: .omitted), version: DeviceEnvironment.appVersion)
            let hasPages = parts.contains(where: \.isPages)
            let files = parts.filter { !$0.isPages }
            let count = Double(files.count + (hasPages ? 1 : 0))
            var urls: [URL] = []
            if hasPages {
                urls.append(
                    try await Self.document(project, plan, imprint, folder) { done in
                        Task { @MainActor in self.progress = done / count }
                    })
            }
            for (index, part) in files.enumerated() {
                try Task.checkCancellation()
                if part == .project {
                    if let url = await projectFile() { urls.append(url) }
                } else if part == .photos {
                    let before = progress
                    urls += try await Self.photos(project, plan, folder) { done in
                        Task { @MainActor in self.progress = before + done / count }
                    }
                } else if part == .film {
                    let before = progress
                    urls.append(try await film(project, plan, folder) { self.progress = before + $0 / count })
                } else {
                    urls += try await Self.write(part, project, plan, imprint, folder)
                }
                progress = Double(index + 1 + (hasPages ? 1 : 0)) / count
            }
            try Task.checkCancellation()
            guard !urls.isEmpty else { throw CocoaError(.fileWriteUnknown) }
            let seconds = Date.now.timeIntervalSince(start).formatted(.number.precision(.fractionLength(1)))
            Log.info(.export, "Made \(parts.map(\.rawValue).joined(separator: ", ")) in \(seconds) s")
            state = .finished(urls)
        } catch is CancellationError {
            Log.info(.export, "Cancelled")
        } catch {
            Log.error(.export, "Failed: \((error as NSError).domain) \((error as NSError).code)")
            state = .failed
        }
    }

    /// Earlier exports go: what was worth keeping has been shared.
    private static func emptyFolder() throws -> URL {
        let all = URL.temporaryDirectory.appending(path: "Exports", directoryHint: .isDirectory)
        try? FileManager.default.removeItem(at: all)
        let folder = all.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    @concurrent nonisolated private static func document(
        _ project: Project, _ plan: ExportPlan, _ imprint: DocumentLayout.Imprint, _ folder: URL,
        onProgress: @Sendable (Double) -> Void
    ) async throws -> URL {
        let pages = DocumentLayout.pages(of: project, plan, imprint)
        let url = folder.appending(path: ExportFiles.fileName(project.name) + ".pdf")
        try PageRenderer.writePDF(pages, title: project.name, to: url) { index in
            try Task.checkCancellation()
            onProgress(Double(index) / Double(pages.count))
        }
        return url
    }

    @concurrent nonisolated private static func write(
        _ part: ExportPlan.Part, _ project: Project, _ plan: ExportPlan,
        _ imprint: DocumentLayout.Imprint, _ folder: URL
    ) async throws -> [URL] {
        guard part == .images else { return try ExportFiles.write(part, of: project, plan, to: folder) }
        var pictures = plan
        pictures.entries = [.plans, .furnishedPlans].map { .init(part: $0, isIncluded: true) }
        let base = ExportFiles.fileName(project.name)
        return try DocumentLayout.pages(of: project, pictures, imprint).enumerated().map { index, page in
            try Task.checkCancellation()
            let name = "\(base) \(index + 1) \(ExportFiles.fileName(page.title)).png"
            let url = folder.appending(path: name)
            try autoreleasepool {
                guard let data = PageRenderer.picture(of: page, side: plan.imageSize).pngData() else {
                    throw CocoaError(.fileWriteUnknown)
                }
                try data.write(to: url)
            }
            return url
        }
    }

    private func film(
        _ project: Project, _ plan: ExportPlan, _ folder: URL, onProgress: (Double) -> Void
    ) async throws -> URL {
        let tour = Tour(project, plan.photographed(in: project))
        let url = folder.appending(path: ExportFiles.fileName(project.name) + ".mp4")
        try await TourFilm(project, light: .morning(of: .now)).write(tour, to: url, onProgress: onProgress)
        return url
    }

    /// One photo of each room, from where it looks best.
    @concurrent nonisolated private static func photos(
        _ project: Project, _ plan: ExportPlan, _ folder: URL,
        onProgress: @escaping @Sendable (Double) -> Void
    ) async throws -> [URL] {
        let rooms = plan.photographed(in: project)
        var urls: [URL] = []
        for (index, (floor, room)) in rooms.enumerated() {
            try Task.checkCancellation()
            guard let view = Photo.View(of: room, on: floor, in: project) else { continue }
            let scene = PhotoScene.lit(
                project.building, project.items, surfaces: project.surfaces, light: .morning(of: .now),
                eye: view.eye)
            let width = plan.imageSize / 2
            let negative = await Photo(scene, view, width: width, height: width * 2 / 3)
                .take(passes: 24) { done, _ in onProgress((Double(index) + done) / Double(rooms.count)) }
            guard let negative else { throw CancellationError() }
            let name = ExportFiles.fileName("\(project.name) \(index + 1) \(room.name)")
            let url = folder.appending(path: name + ".jpg")
            try negative.writeJPEG(to: url, exposure: 0)
            urls.append(url)
        }
        return urls
    }

    /// Small pictures of the first page of every part, and how many pages each has.
    @concurrent nonisolated static func previews(
        _ project: Project, _ plan: ExportPlan
    ) async -> [ExportPlan.Part: (picture: UIImage, count: Int)] {
        var result: [ExportPlan.Part: (picture: UIImage, count: Int)] = [:]
        for part in ExportPlan.Part.allCases where part.isPages && ExportPlan.isAvailable(part, for: project)
        {
            if Task.isCancelled { break }
            var single = plan
            single.entries = [.init(part: part, isIncluded: true)]
            let pages = DocumentLayout.pages(of: project, single, .init(date: "", version: ""))
            guard let first = pages.first else { continue }
            result[part] = (PageRenderer.picture(of: first, side: 360), pages.count)
        }
        return result
    }
}
