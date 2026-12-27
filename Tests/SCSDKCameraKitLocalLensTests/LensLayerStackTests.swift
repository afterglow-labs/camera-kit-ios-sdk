import XCTest
@testable import SCSDKCameraKitReferenceUI

final class LensLayerStackTests: XCTestCase {
    func testBothRailsStackInTapOrderUnderTheCarousel() {
        var stack = LensLayerStack<String>()
        stack.select("carousel", matches: ==)
        var order = LensButtonOrder()
        for index in [7, 22, 1, 7] { order.setEnabled(true, at: index) }
        XCTAssertEqual(order.indices, [7, 22, 1])
        stack.setPersistentBases(order.indices.map(LensButtonSide.label), buttonOrder: order)
        XCTAssertEqual(stack.uniqueLayers(matches: ==), ["R8", "L3", "R2", "carousel"])

        order.setEnabled(false, at: 7)
        order.setEnabled(true, at: 7)
        XCTAssertEqual(order.indices, [22, 1, 7])
        XCTAssertEqual(stack.buttonOrder.indices, [7, 22, 1])
        stack.setPersistentBases(order.indices.map(LensButtonSide.label), buttonOrder: order)
        XCTAssertEqual(stack.uniqueLayers(matches: ==), ["L3", "R2", "R8", "carousel"])
        stack.select("L3", matches: ==)
        XCTAssertEqual(stack.uniqueLayers(matches: ==), ["R2", "R8", "L3"])
        stack.reset()
        XCTAssertTrue(stack.buttonOrder.indices.isEmpty)
    }

    func testStableSlotIDsWhenRestoringOrResizingTheRails() {
        XCTAssertEqual(LensButtonOrder([29, 19, -1, 20, 30, 19, 59, 60, 99, 100, 499, 500]).indices,
                       [29, 19, 20, 30, 59, 60, 99, 100, 499])
        XCTAssertEqual(Array(LensButtonSide.left.visibleIndices(count: 40)), Array(20..<30) + Array(70..<100))
        XCTAssertTrue(LensButtonSide.right.visibleIndices(count: -1).isEmpty)
        XCTAssertEqual(LensButtonSide.left.visibleIndices(count: 2).map(LensButtonSide.label), ["L1", "L2"])
        XCTAssertEqual(LensButtonSide.right.indices.map(LensButtonSide.label), (1...300).map { "R\($0)" })
        XCTAssertEqual(LensButtonSide.left.indices.map(LensButtonSide.label), (1...200).map { "L\($0)" })
        XCTAssertEqual(LensButtonSide.right.visibleIndices(count: 21).last, 30)
        XCTAssertEqual([0, 19, 20, 29, 30, 59].map(LensButtonSide.label), ["R1", "R20", "L1", "L10", "R21", "R50"])
        XCTAssertEqual([60, 69, 70, 99].map(LensButtonSide.label), ["R51", "R60", "L11", "L40"])
        XCTAssertEqual(LensButtonSide.allCases.flatMap(\.indices).sorted(), Array(CameraController.lensButtonIndices))
    }


    func testColumnsUseVisibleAssignmentsWithoutRenumbering() {
        let right = LensButtonSide.right
        XCTAssertEqual(right.columns(count: 300).map(\.count), [100, 100, 100])
        XCTAssertEqual(LensButtonSide.left.columns(count: 200).map(\.count), [100, 100])
        XCTAssertEqual(right.columns(count: 101).map(\.count), [100, 1])
        var names = [String?](repeating: nil, count: 500)
        names[1] = "Glow 12"
        names[3] = "Glow 2"
        names[20] = "A"
        names[30] = "Glow 2"
        names[69] = "Bronze"
        let sorted = right.columns(count: 300, sortNames: names).flatMap { $0 }
        XCTAssertEqual(Array(sorted.prefix(5)), [69, 3, 30, 1, 0])
        XCTAssertEqual(sorted.sorted(), right.indices)
        XCTAssertEqual(right.columns(count: 4, sortNames: names), [[3, 1, 0, 2]])
    }

    func testToolbarSortsBothSidesTogetherAndKeepsLightVariantsWithOriginals() {
        var names = [String?](repeating: nil, count: 500)
        names[0] = "Golden Hour – Light"
        names[1] = "Bronze Gold"
        names[2] = "Golden Hour 2"
        names[3] = "Hidden"
        names[20] = "golden  HOUR"
        names[21] = " Bronze_Gold\u{a0}Light "
        names[22] = "Bronze Gold Sunset"
        let layout = LensButtonLayout(rightCount: 3, leftCount: 3, sortNames: names)
        XCTAssertEqual(layout.orderedIndices, [1, 21, 22, 20, 0, 2])
        XCTAssertEqual(layout.right, [[1, 21, 22]])
        XCTAssertEqual(layout.left, [[20, 0, 2]])
        XCTAssertEqual(LensButtonLayout(rightCount: 3, leftCount: 3).orderedIndices, [0, 1, 2, 20, 21, 22])
        XCTAssertEqual(LensButtonLayout(rightCount: 0, leftCount: 3, sortNames: names).left, [[21, 22, 20]])
        XCTAssertEqual(LensButtonLayout(rightCount: 3, leftCount: 0, sortNames: names).right, [[1, 2, 0]])
    }

    func testLightPairAtColumnBoundaryKeepsBothButtonsInOneScrollView() {
        var names = [String?](repeating: nil, count: 500)
        names[0] = "Golden Hour"
        names[20] = "Golden Hour Light"
        let sparse = LensButtonLayout(rightCount: 100, leftCount: 100, sortNames: names)
        XCTAssertEqual(Array(sparse.right[0].prefix(2)), [0, 20])
        XCTAssertEqual((sparse.right + sparse.left).map(\.count), [100, 100])

        let all = LensButtonSide.allCases.flatMap(\.indices)
        for (n, id) in all.enumerated() { names[id] = n < 299 ? "A \(n)" : "Z \(n)" }
        names[all[299]] = "Bronze Gold Lite"
        names[all[300]] = "Bronze Gold"
        let full = LensButtonLayout(rightCount: 300, leftCount: 200, sortNames: names)
        XCTAssertEqual(Array(full.right[2].suffix(2)), [all[300], all[299]])
        XCTAssertEqual((full.right + full.left).map(\.count), [100, 100, 101, 99, 100])
        XCTAssertEqual((full.right + full.left).flatMap { $0 }, full.orderedIndices)
        XCTAssertEqual(full.orderedIndices.sorted(), Array(0..<500))
        names[all[499]] = nil
        let spare = LensButtonLayout(rightCount: 300, leftCount: 200, sortNames: names)
        XCTAssertEqual(Array(spare.left[0].prefix(2)), [all[300], all[299]])
        XCTAssertEqual((spare.right + spare.left).map(\.count), [100, 100, 100, 100, 100])
    }

    func testMovingAndSwappingPreservesTheActiveLensesInTapOrder() {
        var stack = LensLayerStack<String>()
        stack.setPersistentBases(["A", "B", "C"], buttonOrder: LensButtonOrder([69, 20, 0]))
        stack.swapSlots(69, 99)
        XCTAssertEqual(stack.buttonOrder.indices, [99, 20, 0])
        stack.swapSlots(20, 99)
        XCTAssertEqual(stack.buttonOrder.indices, [20, 99, 0])
        XCTAssertEqual(stack.applied, ["A", "B", "C"])
    }

    func testPersistentControlsStackWithPinnedBaseAndSelectedTop() {
        var stack = LensLayerStack<String>()

        stack.setPersistentBases(["retouch", "noseAdjustments"])
        stack.select("face-sculpt", matches: ==)
        XCTAssertTrue(stack.pinCurrent())
        stack.select("comic", matches: ==)

        XCTAssertEqual(stack.applied, ["retouch", "noseAdjustments", "face-sculpt", "comic"])
        XCTAssertEqual(stack.current, "comic")

        stack.clearTop()
        XCTAssertEqual(stack.applied, ["retouch", "noseAdjustments", "face-sculpt"])

        stack.unpin()
        XCTAssertEqual(stack.applied, ["retouch", "noseAdjustments"])
        XCTAssertNil(stack.current)
    }

    func testPinApplyReplaceClearAndUnpinTransitions() {
        var stack = LensLayerStack<String>()

        stack.select("retouch", matches: ==)
        XCTAssertTrue(stack.pinCurrent())
        XCTAssertEqual(stack.applied, ["retouch"])

        stack.select("comic", matches: ==)
        XCTAssertEqual(stack.applied, ["retouch", "comic"])

        stack.select("neon", matches: ==)
        XCTAssertEqual(stack.applied, ["retouch", "neon"])

        stack.clearTop()
        XCTAssertEqual(stack.applied, ["retouch"])

        stack.select("comic", matches: ==)
        stack.unpin()
        XCTAssertNil(stack.pinnedBase)
        XCTAssertEqual(stack.applied, ["comic"])
    }

    func testSelectingPinnedBaseClearsTopWithoutDuplicatingBase() {
        var stack = LensLayerStack<String>()

        stack.select("retouch", matches: ==)
        XCTAssertTrue(stack.pinCurrent())
        stack.select("comic", matches: ==)
        stack.select("retouch", matches: ==)

        XCTAssertEqual(stack.applied, ["retouch"])
        XCTAssertEqual(stack.current, "retouch")
    }

    func testUnpinningBaseOnlyClearsStack() {
        var stack = LensLayerStack<String>()

        stack.select("retouch", matches: ==)
        XCTAssertTrue(stack.pinCurrent())
        stack.unpin()

        XCTAssertTrue(stack.applied.isEmpty)
        XCTAssertNil(stack.current)
    }

    func testRemovingBasePromotesTopToSoleSelection() {
        var stack = LensLayerStack<String>()

        stack.select("retouch", matches: ==)
        XCTAssertTrue(stack.pinCurrent())
        stack.select("comic", matches: ==)
        stack.remove(where: { $0 == "retouch" })

        XCTAssertNil(stack.pinnedBase)
        XCTAssertEqual(stack.applied, ["comic"])
        XCTAssertEqual(stack.current, "comic")
    }

    func testRemovingTopKeepsPinnedBase() {
        var stack = LensLayerStack<String>()

        stack.select("retouch", matches: ==)
        XCTAssertTrue(stack.pinCurrent())
        stack.select("comic", matches: ==)
        stack.remove(where: { $0 == "comic" })

        XCTAssertEqual(stack.pinnedBase, "retouch")
        XCTAssertEqual(stack.applied, ["retouch"])
        XCTAssertEqual(stack.current, "retouch")
    }

    func testPinRequiresAnUnpinnedCurrentSelection() {
        var stack = LensLayerStack<String>()

        XCTAssertFalse(stack.pinCurrent())
        stack.select("retouch", matches: ==)
        XCTAssertTrue(stack.pinCurrent())
        XCTAssertFalse(stack.pinCurrent())
    }

    func testReplacingBasePromotesCurrentTopAndRemovesPreviousBase() {
        var stack = LensLayerStack<String>()

        stack.select("retouch", matches: ==)
        XCTAssertTrue(stack.pinCurrent())
        stack.select("comic", matches: ==)

        XCTAssertTrue(stack.replaceBaseWithCurrent())
        XCTAssertEqual(stack.pinnedBase, "comic")
        XCTAssertNil(stack.selectedTop)
        XCTAssertEqual(stack.applied, ["comic"])
    }

    func testResetClearsEveryLayer() {
        var stack = LensLayerStack<String>()

        stack.setPersistentBases(["persistent-retouch", "persistent-noseAdjustments"])
        stack.select("retouch", matches: ==)
        XCTAssertTrue(stack.pinCurrent())
        stack.select("comic", matches: ==)
        stack.reset()

        XCTAssertTrue(stack.persistentBases.isEmpty)
        XCTAssertNil(stack.pinnedBase)
        XCTAssertNil(stack.selectedTop)
        XCTAssertTrue(stack.applied.isEmpty)
    }
}
