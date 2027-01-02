import RealityKit
import SDCore
import SDParametric
import SDPersistence
import SDRender
import UIKit

/// Photos on the walls, floors and ceilings they show, in the home's own coordinates.
@MainActor
final class PhotoOverlay {
    let root = Entity()
    private var shown: [SitePhoto.ID: Entity] = [:]

    /// Each takes about 9 MB. More than these hardly add anything in one room.
    private static let limit = 8
    private nonisolated static let side = 1536

    init() {
        // The real wall shows through a little, so that one sees whether the photo fits.
        root.components.set(OpacityComponent(opacity: 0.92))
    }

    /// - Parameter photos: of one room, newest first. Newer ones are in front.
    func show(_ photos: [SitePhoto], on floor: Floor, from store: SitePhotoStore) {
        let wanted = photos.prefix(Self.limit)
        for (id, entity) in shown where !wanted.contains(where: { $0.id == id }) {
            entity.removeFromParent()
            shown[id] = nil
        }
        for (index, photo) in wanted.enumerated() where shown[photo.id] == nil {
            let entity = Entity()
            shown[photo.id] = entity
            root.addChild(entity)
            // Like colours, in front of what LiDAR takes for the wall.
            let order = min(photos.count - 1 - index, 30)
            let gap = 0.03 + Double(order) * 0.001
            let file = store.picture(of: photo.id)
            Task {
                let work = Task.detached(priority: .userInitiated) {
                    (PhotoMesher.mesh(photo, in: floor, gap: gap), SitePicture.load(file, side: Self.side))
                }
                let (mesh, image) = await work.value
                guard let image, !mesh.indices.isEmpty,
                    let shape = try? HomeRenderer.resource(mesh, name: "photo"),
                    let texture = try? await TextureResource(
                        image: image, withName: nil,
                        options: .init(semantic: .color, mipmapsMode: .allocateAndGenerateAll))
                else { return }
                var material = UnlitMaterial()
                material.color = .init(tint: .white, texture: .init(texture))
                entity.components.set(ModelComponent(mesh: shape, materials: [material]))
            }
        }
    }
}
