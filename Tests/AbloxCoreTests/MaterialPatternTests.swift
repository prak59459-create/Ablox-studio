import XCTest
@testable import AbloxCore

/// Settings → Graphics → "Patterns on every material" (suggestion box,
/// 2026-11-23: a picture on every material, like wood already has).
final class MaterialPatternTests: XCTestCase {

    func testEveryMaterialGetsAPatternWhenItIsOn() {
        for kind in MaterialKind.allCases {
            XCTAssertNotEqual(kind.pattern(onEveryMaterial: true), .none, "\(kind)")
        }
        let patterns = MaterialKind.allCases.map { $0.pattern(onEveryMaterial: true) }
        XCTAssertEqual(Set(patterns.filter { [.pebbles, .brushed, .shine, .weave, .tubes].contains($0) }).count, 5,
                       "each plain material its own pattern")
    }

    func testOffKeepsTheMaterialsAsTheyWere() {
        for kind in MaterialKind.allCases {
            XCTAssertEqual(kind.pattern(onEveryMaterial: false), kind.pattern, "\(kind)")
        }
        XCTAssertEqual(MaterialKind.plastic.pattern, .none)
        XCTAssertEqual(MaterialKind.wood.pattern(onEveryMaterial: true), .grain, "natural ones keep theirs")
    }

    func testAPatternedPartIsNotDrawnFromThePalette() {
        var block = BlockData(name: "Crate")
        block.material = .plastic
        XCTAssertTrue(RenderMerging.usesPalette(block, marked: false))
        XCTAssertFalse(RenderMerging.usesPalette(block, marked: false, patternsOnEveryMaterial: true))
    }

    func testTheSettingStartsOffAndIsKept() throws {
        XCTAssertFalse(PlayPreferences().patternsOnEveryMaterial)
        let old = try JSONDecoder().decode(PlayPreferences.self, from: Data("{}".utf8))
        XCTAssertFalse(old.patternsOnEveryMaterial)
        var on = PlayPreferences()
        on.patternsOnEveryMaterial = true
        XCTAssertTrue(try JSONDecoder().decode(PlayPreferences.self, from: JSONEncoder().encode(on)).patternsOnEveryMaterial)
    }
}
