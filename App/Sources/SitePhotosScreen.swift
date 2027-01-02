import QuickLook
import SDAR
import SDCore
import SDPersistence
import SwiftUI

/// Photos of walls by room, with the place they were taken from.
struct SitePhotosScreen: View {
    let session: ProjectSession
    @Environment(\.dismiss) private var dismiss
    @State private var photos: [SitePhoto] = []
    @State private var deleting: SitePhoto?
    @State private var open: [SitePhoto.ID] = []

    private struct RoomPhotos: Identifiable {
        let id: Room.ID?
        let name: String
        var photos: [SitePhoto]
    }

    private var groups: [RoomPhotos] {
        let rooms = session.project.building.floors.flatMap(\.rooms)
        let known = Set(rooms.map(\.id))
        let others = photos.filter { photo in photo.room.map { !known.contains($0) } ?? true }
        return
            (rooms.map { room in
                RoomPhotos(id: room.id, name: room.name, photos: photos.filter { $0.room == room.id })
            } + [RoomPhotos(id: nil, name: String(localized: "Elsewhere"), photos: others)])
            .filter { !$0.photos.isEmpty }
    }

    var body: some View {
        NavigationStack(path: $open) {
            List {
                ForEach(groups) { group in
                    Section(group.name) {
                        ForEach(group.photos) { photo in
                            NavigationLink(value: photo.id) {
                                SitePhotoRow(photo: photo, file: session.photos.picture(of: photo.id))
                            }
                            .swipeActions {
                                Button("Delete", systemImage: "trash", role: .destructive) {
                                    deleting = photo
                                }
                            }
                        }
                    }
                }
            }
            .overlay { if photos.isEmpty { empty } }
            .navigationTitle("Photos of Walls")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
            .navigationDestination(for: SitePhoto.ID.self) { id in
                if let index = photos.firstIndex(where: { $0.id == id }) {
                    SitePhotoPage(
                        photo: note(at: index), file: session.photos.picture(of: id),
                        floor: session.floor(photos[index].floor), onDelete: { deleting = photos[index] })
                }
            }
        }
        .confirmationDialog(
            "Delete this photo?",
            isPresented: .init(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
            titleVisibility: .visible, presenting: deleting
        ) { photo in
            Button("Delete Photo", role: .destructive) { delete(photo) }
        } message: { _ in
            Text("It can't be taken again once the wall is covered.")
        }
        .onAppear { photos = session.photos.list() }
    }

    private var empty: some View {
        ContentUnavailableView(
            "No Photos Yet", systemImage: "photo.on.rectangle",
            description: Text(
                "Tap View in Your Home, and choose Photos of Walls in the menu there. Photograph pipes and cables before they are covered: later the camera shows them in their place on the finished wall."
            ))
    }

    /// What is written is saved at once.
    private func note(at index: Int) -> Binding<SitePhoto> {
        let id = photos[index].id
        let old = photos[index]
        return Binding {
            photos.first { $0.id == id } ?? old
        } set: { new in
            guard let index = photos.firstIndex(where: { $0.id == id }), photos[index] != new else { return }
            photos[index] = new
            session.updatePhoto(new)
        }
    }

    private func delete(_ photo: SitePhoto) {
        guard session.deletePhoto(photo.id) else { return }
        open = []
        photos.removeAll { $0.id == photo.id }
    }
}

private struct SitePhotoRow: View {
    let photo: SitePhoto
    let file: URL

    var body: some View {
        HStack(spacing: 14) {
            SitePhotoImage(file: file, side: 240)
                .frame(width: 72, height: 72)
                .clipShape(.rect(cornerRadius: 10))
            VStack(alignment: .leading, spacing: 4) {
                if !photo.note.isEmpty { Text(photo.note).lineLimit(2) }
                Text(photo.date, format: .dateTime.day().month().year().hour().minute())
                    .font(photo.note.isEmpty ? .body : .footnote)
                    .foregroundStyle(photo.note.isEmpty ? .primary : .secondary)
            }
        }
    }
}

private struct SitePhotoPage: View {
    @Binding var photo: SitePhoto
    let file: URL
    let floor: Floor?
    let onDelete: () -> Void
    @State private var preview: URL?

    var body: some View {
        List {
            Section {
                Button {
                    preview = file
                } label: {
                    SitePhotoImage(file: file, side: 1400, mode: .fit)
                        .frame(maxWidth: .infinity, minHeight: 260, maxHeight: 420)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Photo")
                .accessibilityHint("Opens it to zoom in")
                .listRowInsets(.init())
            }
            Section("Note") {
                TextField(
                    "For example: water pipe, 40 cm from the corner", text: $photo.note, axis: .vertical)
            }
            if let floor, let room = floor.rooms.first(where: { $0.id == photo.room }) {
                Section("Taken From") {
                    SitePhotoMap(photo: photo, floor: floor, room: room).frame(height: 180)
                }
            }
            Section {
                Button("Delete Photo", role: .destructive, action: onDelete)
            }
        }
        .navigationTitle(Text(photo.date, format: .dateTime.day().month().year()))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .primaryAction) { ShareLink(item: file) } }
        .quickLookPreview($preview)
    }
}

/// Reads the picture in the background, no larger than it has to be.
private struct SitePhotoImage: View {
    let file: URL
    let side: Int
    var mode = ContentMode.fill
    @State private var image: CGImage?

    var body: some View {
        ZStack {
            if let image {
                Image(decorative: image, scale: 1).resizable().aspectRatio(contentMode: mode)
            } else {
                Rectangle().fill(.quaternary)
            }
        }
        .task(id: file) {
            let (file, side) = (file, side)
            image = await Task.detached { SitePicture.load(file, side: side) }.value
        }
    }
}

/// The room from above with the phone in it and the way it looked.
private struct SitePhotoMap: View {
    let photo: SitePhoto
    let floor: Floor
    let room: Room

    var body: some View {
        Canvas { context, size in
            let outline = floor.outline(of: room)
            let eye: PlanPoint = [photo.eye.x, photo.eye.z]
            guard let bounds = PlanGeometry.bounds(outline + [eye]) else { return }
            let extent = bounds.max - bounds.min
            let margin = 14.0
            let scale = min(
                (size.width - 2 * margin) / max(extent.x, 0.1),
                (size.height - 2 * margin) / max(extent.y, 0.1))
            let middle = (bounds.min + bounds.max) / 2
            func place(_ point: PlanPoint) -> CGPoint {
                CGPoint(
                    x: size.width / 2 + (point.x - middle.x) * scale,
                    y: size.height / 2 + (point.y - middle.y) * scale)
            }
            var walls = Path()
            walls.addLines(outline.map(place))
            walls.closeSubpath()
            context.fill(walls, with: .color(.accentColor.opacity(0.12)))

            let ahead = PlanPoint(x: photo.ahead.x, y: photo.ahead.z)
            if ahead.length > 0.2 {
                // Only as far as the walls.
                var inside = context
                inside.clip(to: walls)
                let side = PlanPoint(x: photo.right.x, y: photo.right.z)
                var view = Path()
                let (left, right) = (ahead - side * photo.edges.left, ahead + side * photo.edges.right)
                view.addLines([place(eye), place(eye + left * 20), place(eye + right * 20)])
                view.closeSubpath()
                inside.fill(view, with: .color(.accentColor.opacity(0.35)))
            }
            context.stroke(walls, with: .color(.primary), style: .init(lineWidth: 3, lineJoin: .round))
            let dot = CGRect(x: place(eye).x - 7, y: place(eye).y - 7, width: 14, height: 14)
            context.fill(Path(ellipseIn: dot), with: .color(.accentColor))
            context.stroke(Path(ellipseIn: dot), with: .color(.white), lineWidth: 2)
        }
        .accessibilityElement()
        .accessibilityLabel("Plan of \(room.name) with the place of the photo")
    }
}
