import Testing
@testable import MoyoKit

@Test("Five templates, in menu order")
func fiveTemplates() {
    #expect(PatternTemplate.allCases.map(\.title) == [
        "Digital Clock", "Analog Clock", "Tiled Waves", "Cellular Membrane", "Reaction Waves",
    ])
}

@Test("Moyo starts with the Digital Clock")
func standardTemplate() {
    #expect(PatternTemplate.standard == .digitalClock)
}
