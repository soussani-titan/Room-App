import SDExport
import SwiftUI

extension ExportPlan.Preset {
    var title: LocalizedStringKey {
        switch self {
        case .book: "Design Book"
        case .builder: "For a Builder"
        case .installers: "For the Electrician and Plumber"
        case .joiner: "For the Kitchen and Wardrobe Maker"
        case .shopping: "Shopping List"
        case .preview: "Share a Preview"
        case .model: "3D and CAD"
        case .custom: "Something Else"
        }
    }

    var summary: LocalizedStringKey {
        switch self {
        case .book: "Plans, walls, rooms and furniture in one PDF"
        case .builder: "Plans, walls, doors, windows, sockets and pipes with all sizes"
        case .installers: "Sockets, lights and pipes on plans, on walls and as a list"
        case .joiner: "Every cabinet with exact sizes"
        case .shopping: "Everything to buy with prices, as a PDF and a spreadsheet"
        case .preview: "Photos, a video, a 3D web page and pictures of the plans"
        case .model: "For AR, Blender, SketchUp and CAD programs"
        case .custom: "Choose every part yourself"
        }
    }

    var symbol: String {
        switch self {
        case .book: "book.closed"
        case .builder: "hammer"
        case .installers: "powerplug"
        case .joiner: "cabinet"
        case .shopping: "cart"
        case .preview: "photo"
        case .model: "cube"
        case .custom: "slider.horizontal.3"
        }
    }
}

extension ExportPlan.Part {
    var title: LocalizedStringKey {
        switch self {
        case .cover: "Cover"
        case .plans: "Floor Plans"
        case .furnishedPlans: "Furnished Plans"
        case .rooms: "Rooms"
        case .elevations: "Walls, Room by Room"
        case .openings: "Doors and Windows"
        case .connections: "Sockets, Lights and Pipes"
        case .finishes: "Paint, Tiles and Flooring"
        case .furniture: "Furniture"
        case .shopping: "Shopping List"
        case .kitchens: "Kitchens"
        case .builtIns: "Built-In Furniture"
        case .check: "Space Check"
        case .photos: "Photos of Rooms"
        case .film: "Video Tour"
        case .images: "Pictures of Plans"
        case .page: "3D Web Page"
        case .usdz: "3D Model (USDZ)"
        case .obj: "3D Model (OBJ)"
        case .glb: "3D Model (GLB)"
        case .dxf: "CAD Plans (DXF)"
        case .svg: "Drawings (SVG)"
        case .workbook: "Spreadsheet (XLSX)"
        case .csv: "Lists (CSV)"
        case .project: "SpaceDraft Project"
        }
    }

    /// What a file is good for.
    var summary: LocalizedStringKey {
        switch self {
        case .film: "A slow look around each room, MP4"
        case .photos: "With real light and shadows. Takes a few minutes"
        case .images: "PNG"
        case .page: "To turn and walk through in any browser on a computer, offline"
        case .usdz: "Opens on any iPhone and Mac, also in AR"
        case .obj: "For Blender, SketchUp and others, with materials"
        case .glb: "For browsers and game engines"
        case .dxf: "Full size in millimetres, one file per floor"
        case .svg: "For drawing programs, one file per floor"
        case .workbook: "Rooms, doors, windows and furniture for Excel or Numbers"
        case .csv: "The same lists as plain text"
        case .project: "The whole project, to open on another phone"
        case .cover, .plans, .furnishedPlans, .rooms, .elevations, .openings, .connections, .finishes,
            .furniture, .shopping, .kitchens, .builtIns, .check:
            ""
        }
    }
}
