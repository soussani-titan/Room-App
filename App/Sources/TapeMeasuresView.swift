import SDCore
import SDDesign
import SDSolve
import SDUIKit
import SwiftUI

/// Everything measured by hand on a floor, and how well the plan matched it.
struct TapeMeasuresView: View {
    let session: ProjectSession
    let floorID: Floor.ID
    @Environment(\.units) private var units
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Group {
                if let floor = session.floor(floorID), !floor.measurements.isEmpty {
                    list(floor, Calibrator().fit(floor))
                } else {
                    ContentUnavailableView(
                        "No Tape Measures Yet", systemImage: "ruler",
                        description: Text(
                            "Measure one long side of each room, tap that wall on the plan and enter the length. The plan is corrected to match."
                        ))
                }
            }
            .navigationTitle("Tape Measures")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
    }

    private func list(_ floor: Floor, _ result: Calibrator.Result) -> some View {
        List {
            Section {
                ForEach(floor.measurements) { measurement in
                    if let fit = result.fits.first(where: { $0.id == measurement.id }) {
                        row(measurement, fit, in: floor)
                    }
                }
                .onDelete { offsets in
                    for id in offsets.map({ floor.measurements[$0].id }) {
                        session.removeMeasurement(id, on: floorID)
                    }
                }
            } footer: {
                VStack(alignment: .leading, spacing: 8) {
                    if result.largestMisfit > Calibrator.conflict {
                        Text(
                            "These lengths can't all be right at once. Check the marked ones, or measure again."
                        )
                        .foregroundStyle(.red)
                    }
                    Text(
                        "Where you measured, the plan was off by about \(units.smallLength(result.typicalScanError)). Expect about the same everywhere else."
                    )
                    if result.scale != 1 {
                        Text("The whole plan was slightly too small or too large. That was corrected too.")
                    }
                }
            }
        }
    }

    private func row(_ measurement: TapeMeasure, _ fit: Calibrator.Fit, in floor: Floor) -> some View {
        let isOff = abs(fit.misfit) > Calibrator.conflict
        return HStack {
            VStack(alignment: .leading, spacing: 2) {
                title(measurement, in: floor)
                if isOff {
                    Text("Off by \(units.smallLength(abs(fit.misfit))) from the others")
                        .font(.footnote).foregroundStyle(.red)
                } else {
                    Text("Before: \(show(fit.scanned, measurement))").font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer()
            if fit.isSuspect {
                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.red)
                    .accessibilityLabel("Probably wrong")
            }
            Text(show(measurement.distance, measurement)).monospacedDigit()
        }
        .accessibilityElement(children: .combine)
    }

    private func show(_ value: Double, _ measurement: TapeMeasure) -> String {
        if case .thickness = measurement.target { units.smallLength(value) } else { units.length(value) }
    }

    private func title(_ measurement: TapeMeasure, in floor: Floor) -> Text {
        switch measurement.target {
        case .side(let wall, let face):
            guard let side = floor.side(wall, face),
                let room = floor.rooms.first(where: { $0.id == side.room })
            else { return Text("Wall") }
            return Text("\(room.name), \(Text(Floor.position(of: side).title))")
        case .thickness(let wall):
            let beside = floor.roomsBeside(wall)
            switch (beside.positive, beside.negative) {
            case (let a?, let b?): return Text("Wall between \(a.name) and \(b.name)")
            case (let room?, nil), (nil, let room?): return Text("Outside wall, \(room.name)")
            case (nil, nil): return Text("Wall")
            }
        }
    }
}
