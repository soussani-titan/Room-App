import Foundation
import SDCore
import SDDesign
import SDPlan2D

/// Writes the parts of an export that are files of their own.
///
/// The document and pictures need fonts and come from the platform layer. The project file comes
/// from the store.
public enum ExportFiles {
    /// - Parameter folder: an empty folder that exists.
    /// - Returns: the new files. Empty for parts written elsewhere.
    public static func write(
        _ part: ExportPlan.Part, of project: Project, _ plan: ExportPlan, to folder: URL
    ) throws -> [URL] {
        let base = fileName(project.name)
        let project = plan.selected(from: project)
        func file(_ ending: String) -> URL { folder.appendingPathComponent(base + ending) }

        switch part {
        case .page:
            try Data(HomePage.html(project, plan).utf8).write(to: file(".html"))
            return [file(".html")]
        case .usdz:
            try USDWriter.write(ExportModel(project), to: file(".usdz"))
            return [file(".usdz")]
        case .obj:
            // A zip, because the model needs its materials beside it.
            try OBJWriter.write(ExportModel(project), to: file(" OBJ.zip"))
            return [file(" OBJ.zip")]
        case .glb:
            try GLBWriter.data(ExportModel(project)).write(to: file(".glb"))
            return [file(".glb")]
        case .dxf, .svg:
            var used: Set<String> = []
            return try project.building.floors.map { floor in
                var options = FloorPlan.Options(
                    scale: planScale, units: plan.units, finished: plan.finished,
                    showsDimensions: plan.showsDimensions)
                options.items = project.items
                options.numbers = ConnectionList(project.building, project.items).numbers(on: floor.id)
                options.lowered = floor.loweredShapes(project.surfaces)
                options.wells = StairWell.all(in: project.building, project.items)
                let drawing = FloorPlan.drawing(of: floor, options)
                let isCAD = part == .dxf
                let text =
                    isCAD
                    ? DXFWriter.dxf(drawing, scale: planScale) : SVGWriter.svg(drawing, scale: planScale)
                var name = project.building.floors.count > 1 ? " " + fileName(floor.name) : ""
                while !used.insert(name.lowercased()).inserted { name += " 2" }
                let url = file(name + (isCAD ? ".dxf" : ".svg"))
                try Data(text.utf8).write(to: url)
                return url
            }
        case .workbook:
            try XLSXWriter.write(tables(project, plan), units: plan.units, to: file(".xlsx"))
            return [file(".xlsx")]
        case .csv:
            return try tables(project, plan).map { table in
                let url = file(" \(table.title).csv")
                try Data(CSVWriter.csv(table, units: plan.units).utf8).write(to: url)
                return url
            }
        case .cover, .plans, .furnishedPlans, .rooms, .elevations, .openings, .connections, .finishes,
            .furniture, .shopping, .kitchens, .builtIns, .check, .photos, .film, .images, .project:
            return []
        }
    }

    /// Points per metre where nothing else decides: about 1:50.
    private static let planScale = 60.0

    private static func tables(_ project: Project, _ plan: ExportPlan) -> [Table] {
        [
            Schedules.rooms(project.building, finished: plan.finished), Schedules.openings(project.building),
            Schedules.finishes(project), Schedules.ceilings(project), Schedules.furniture(project),
            Schedules.cabinets(project), Schedules.connections(project, plan.units),
            Schedules.connectionCounts(project), Schedules.shopping(project, plan.units),
            Schedules.costs(project),
        ].filter { !$0.isEmpty }
    }

    /// A name every system accepts.
    public static func fileName(_ name: String) -> String {
        let plain = String(
            name.map { character in
                "/\\:*?\"<>|".contains(character) || character.unicodeScalars.contains { $0.value < 32 }
                    ? "-" : character
            }
        ).trimmingCharacters(in: CharacterSet(charactersIn: " ."))
        return plain.isEmpty ? "Home" : String(plain.prefix(60))
    }
}
