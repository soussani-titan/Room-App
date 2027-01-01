import SDCore
import Testing

private func close(_ a: Double?, _ b: Double) -> Bool { a.map { abs($0 - b) < 1e-9 } ?? false }

@Test func lengthsReadWell() {
    #expect(UnitSystem.metric.length(3.454) == "3.45 m")
    #expect(UnitSystem.metric.shortLength(-0.001) == "0.00")
    #expect(UnitSystem.metric.smallLength(0.12) == "12 cm")
    #expect(UnitSystem.metric.smallLength(0.0155) == "1.6 cm")
    #expect(UnitSystem.metric.area(8.06) == "8.1 m²")
    #expect(UnitSystem.metric.area(54.4) == "54 m²")
    #expect(UnitSystem.imperial.length(3.4544) == "11′ 4″")
    #expect(UnitSystem.imperial.length(0.3047) == "1′ 0″", "Twelve inches carry over")
    #expect(UnitSystem.imperial.length(1.0287) == "3′ 4½″")
    #expect(UnitSystem.imperial.smallLength(0.12065) == "4¾″")
    #expect(UnitSystem.imperial.smallLength(0.0127) == "½″")
    #expect(UnitSystem.imperial.smallLength(0) == "0″")
    #expect(UnitSystem.imperial.area(9.290304) == "100 sq ft")
}

@Test func typedLengthsAreUnderstood() {
    let metric: [(String, Double)] = [
        ("3.45", 3.45), ("3,45", 3.45), ("345", 3.45), ("3450", 3.45), ("345 cm", 3.45), ("3450mm", 3.45),
        ("3.45 m", 3.45), ("11' 4\"", 3.4544), ("11′ 4½″", 3.4671), (" 12 ", 12),
    ]
    for (text, value) in metric { #expect(close(UnitSystem.metric.parse(text, .room), value), "\(text)") }
    #expect(close(UnitSystem.metric.parse("12", .small), 0.12))
    #expect(close(UnitSystem.metric.parse("15mm", .small), 0.015))
    let imperial: [(String, Double)] = [
        ("11' 4\"", 3.4544), ("11 4", 3.4544), ("11 4 1/2", 3.4671), ("11.5", 3.5052), ("136\"", 3.4544),
        ("11ft 4in", 3.4544), ("11’ 4”", 3.4544), ("345 cm", 3.45),
    ]
    for (text, value) in imperial { #expect(close(UnitSystem.imperial.parse(text, .room), value), "\(text)") }
    #expect(close(UnitSystem.imperial.parse("4 3/4", .small), 0.12065))
    for text in ["", "abc", "-3", "0", "1/0", "3.4.5", "'", "nan", "inf", "3 m m", "1e999"] {
        #expect(UnitSystem.metric.parse(text, .room) == nil, "\(text)")
        #expect(UnitSystem.imperial.parse(text, .room) == nil, "\(text)")
    }
}

@Test func whatIsShownCanBeTypedBack() {
    for unit in UnitSystem.allCases {
        for step in 1...600 {
            let text = unit.length(Double(step) * 0.0254)
            let value = unit.parse(text, .room)
            #expect(value.map { unit.length($0) } == text, "\(text)")
        }
    }
}
