import SDCatalog
import SDCore

/// Builds the 3D shape of catalog items.
public enum FurnitureMesher {
    public struct Part: Sendable, Equatable {
        public let slot: Slot
        public let mesh: MeshData
    }

    /// The item around the middle of its base: x to the right, y up, front towards z.
    /// Nothing but the railing of stairs reaches outside of `size`.
    public static func parts(_ shape: Shape, size: SIMD3<Double>) -> [Part] {
        // Soft and slanted parts can reach a few millimetres too far. Real products must not.
        let half = SIMD3<Float>(size) / 2
        // The railing goes on above the last step.
        let top = if case .stairs = shape { size.y + Stairs.railHeight + 0.1 } else { size.y }
        return rough(shape, size: size).map { part in
            var mesh = part.mesh
            mesh.clamp([-half.x, 0, -half.z], [half.x, Float(top), half.z])
            return Part(slot: part.slot, mesh: mesh)
        }
    }

    /// Somebody's own 3D model, also before it is part of the catalog.
    public static func parts(of piece: OwnPiece) -> [Part] { piece.meshes(size: piece.size) }

    /// The shape of a placed item.
    public static func parts(_ item: PlacedItem) -> [Part] {
        let parts = parts(item.shape, size: item.size)
        return item.isMirrored ? parts.map { Part(slot: $0.slot, mesh: $0.mesh.mirrored) } : parts
    }

    static func rough(_ shape: Shape, size: SIMD3<Double>) -> [Part] {
        if case .own(let id) = shape, let piece = Catalog.ownPiece(id) { return piece.meshes(size: size) }
        var shaper = Shaper()
        shaper.build(shape, size)
        return shaper.meshes.map { Part(slot: $0.slot, mesh: $0.mesh) }
    }
}

extension Shaper {
    mutating func build(_ shape: Shape, _ size: SIMD3<Double>) {
        let (w, h, d) = (size.x, size.y, size.z)
        switch shape {
        case .sofa(let sofa): self.sofa(sofa, w, h, d)
        case .bed(let bed): self.bed(bed, w, h, d)
        case .bunkBed: bunkBed(w, h, d)
        case .crib: crib(w, h, d)
        case .table(let table): self.table(table, w, h, d)
        case .chair(let chair): self.chair(chair, w, h, d)
        case .officeChair: officeChair(w, h, d)
        case .stool(let style): stool(style, w, h, d)
        case .bench(let hasBack): bench(hasBack, w, h, d)
        case .pouf: pouf(w, h, d)
        case .ottoman: ottoman(w, h, d)
        case .cabinet(let cabinet): self.cabinet(cabinet, w, h, d)
        case .coatRack: coatRack(w, h, d)
        case .rug(let isRound): rug(isRound, w, h, d)
        case .television(let stand): television(stand, w, h, d)
        case .lamp(let lamp): self.lamp(lamp, w, h, d)
        case .plant(let plant): self.plant(plant, w, h, d)
        case .picture(let isMirror, let isRound): picture(isMirror, isRound, w, h, d)
        case .vase: vase(w, h, d)
        case .clock: clock(w, h, d)
        case .curtain: curtain(w, h, d)
        case .blind: blind(w, h, d)
        case .fridge(let style): fridge(style, w, h, d)
        case .oven: oven(w, h, d)
        case .hob(let zones): hob(zones, w, h, d)
        case .hood: hood(w, h, d)
        case .dishwasher: dishwasher(w, h, d)
        case .microwave: microwave(w, h, d)
        case .washer: washer(w, h, d)
        case .kitchenSink(let bowls): kitchenSink(bowls, w, h, d)
        case .insetSink(let bowls): insetSink(bowls, w, h, d)
        case .worktop(let worktop): self.worktop(worktop, w, h, d)
        case .stairs(let stairs): self.stairs(stairs)
        case .toilet(let isWallHung): toilet(isWallHung, w, h, d)
        case .bidet: bidet(w, h, d)
        case .washbasin(let hasTap): washbasin(hasTap, w, h, d)
        case .vanity(let basins): vanity(basins, w, h, d)
        case .bathtub(let isFreestanding): bathtub(isFreestanding, w, h, d)
        case .shower(let front): shower(front, w, h, d)
        case .towelRadiator: towelRadiator(w, h, d)
        case .radiator: radiator(w, h, d)
        case .airConditioner: airConditioner(w, h, d)
        case .parasol: parasol(w, h, d)
        case .lounger: lounger(w, h, d)
        case .grill: grill(w, h, d)
        case .planter: planter(w, h, d)
        case .piano(let style): piano(style, w, h, d)
        case .fireplace: fireplace(w, h, d)
        case .connection(let kind, let count): connection(kind, count, w, h, d)
        case .cooker(let zones): cooker(zones, w, h, d)
        case .waterHeater: waterHeater(w, h, d)
        case .gadget(let gadget): self.gadget(gadget, w, h, d)
        case .sport(let sport): self.sport(sport, w, h, d)
        case .highChair: highChair(w, h, d)
        case .pet(let pet): self.pet(pet, w, h, d)
        case .ornament(let ornament): self.ornament(ornament, w, h, d)
        case .own, .box: box(.body, -w / 2...w / 2, 0...h, -d / 2...d / 2)
        }
    }
}
