import XCTest
import ApplicationServices
@testable import DockCounts

final class ModelsTests: XCTestCase {
    func testCountsLabelUsesCompactSemanticFormatting() {
        XCTAssertEqual(WindowCounts(minimized: 0, total: 1).label, "1")
        XCTAssertEqual(WindowCounts(minimized: 0, total: 3).label, "3")
        XCTAssertEqual(WindowCounts(minimized: 2, total: 5).label, "5↓2")
    }

    func testDockEntryAggregatesMultiplePIDs() {
        let e1 = AXUIElementCreateApplication(101)
        let e2 = AXUIElementCreateApplication(102)
        let w1 = WindowRecord(element: e1, title: "Main", minimized: false, isMain: true, pid: 101)
        let w2 = WindowRecord(element: e2, title: "Draft", minimized: true, isMain: false, pid: 102)
        let entry = DockEntry(
            pid: 101,
            pids: [101, 102],
            name: "Multi",
            url: URL(fileURLWithPath: "/Applications/Multi.app"),
            frame: CGRect(x: 0, y: 0, width: 48, height: 48),
            windows: [w1, w2]
        )
        XCTAssertEqual(entry.pids, [101, 102])
        XCTAssertEqual(entry.counts, WindowCounts(minimized: 1, total: 2))
    }

    func testAccessibilityToAppKitCoordinatesAcrossDisplays() {
        XCTAssertEqual(
            Geometry.appKitRect(CGRect(x: -800, y: -100, width: 50, height: 40), primaryHeight: 900),
            CGRect(x: -800, y: 960, width: 50, height: 40)
        )
        XCTAssertEqual(
            Geometry.appKitRect(CGRect(x: 100, y: 850, width: 40, height: 40), primaryHeight: 900).minY,
            10
        )
    }

    func testHiddenDockIsNotVisible() {
        let screens = [CGRect(x: 0, y: 0, width: 1440, height: 900)]
        XCTAssertFalse(Geometry.isVisible(CGRect(x: -45, y: 300, width: 50, height: 50), screens: screens))
        XCTAssertTrue(Geometry.isVisible(CGRect(x: 0, y: 300, width: 50, height: 50), screens: screens))
    }

    func testTabGroupCollapsingAndOverlappingIndependentWindows() {
        let baseFrame = CGRect(x: 120, y: 80, width: 900, height: 640)
        func makeCandidate(
            id: Int,
            title: String,
            minimized: Bool = true,
            frame: CGRect? = baseFrame,
            tabTitles: [String] = []
        ) -> AX.WindowTabGrouper.Candidate {
            let record = WindowRecord(
                element: AXUIElementCreateApplication(pid_t(200 + id)),
                title: title,
                minimized: minimized,
                isMain: false,
                pid: 200
            )
            return AX.WindowTabGrouper.Candidate(record: record, frame: frame, tabTitles: tabTitles)
        }

        // 1. Reordered minimized 3-tab group collapses to the host window.
        let groupResult = AX.WindowTabGrouper.collapse([
            makeCandidate(id: 1, title: "Alpha", tabTitles: ["Alpha", "Beta", "Gamma"]),
            makeCandidate(id: 2, title: "Gamma"),
            makeCandidate(id: 3, title: "Beta"),
        ])
        XCTAssertEqual(groupResult.map(\.title), ["Alpha"])

        // 2. Completely overlapping independent minimized windows without AXTabGroup are never collapsed.
        let independentResult = AX.WindowTabGrouper.collapse([
            makeCandidate(id: 1, title: "Alpha"),
            makeCandidate(id: 2, title: "Alpha"),
            makeCandidate(id: 3, title: "Gamma"),
        ])
        XCTAssertEqual(independentResult.map(\.title), ["Alpha", "Alpha", "Gamma"])

        // 3. Merged 3-tab group plus an overlapping independent window (unique or duplicate title) keeps both.
        let mixedUniqueResult = AX.WindowTabGrouper.collapse([
            makeCandidate(id: 1, title: "Alpha", tabTitles: ["Alpha", "Beta", "Gamma"]),
            makeCandidate(id: 2, title: "Gamma"),
            makeCandidate(id: 3, title: "Beta"),
            makeCandidate(id: 4, title: "Delta"),
        ])
        XCTAssertEqual(mixedUniqueResult.map(\.title), ["Alpha", "Delta"])

        let mixedDuplicateTitleResult = AX.WindowTabGrouper.collapse([
            makeCandidate(id: 1, title: "Alpha", tabTitles: ["Alpha", "Beta", "Gamma"]),
            makeCandidate(id: 2, title: "Gamma"),
            makeCandidate(id: 3, title: "Beta"),
            makeCandidate(id: 4, title: "Beta"),
        ])
        XCTAssertEqual(mixedDuplicateTitleResult.map(\.title), ["Alpha", "Beta"])

        // 4. Duplicate tab titles inside the same group collapse cleanly via multiset slots.
        let duplicateTabsResult = AX.WindowTabGrouper.collapse([
            makeCandidate(id: 1, title: "Untitled", tabTitles: ["Untitled", "Untitled", "Notes"]),
            makeCandidate(id: 2, title: "Untitled"),
            makeCandidate(id: 3, title: "Notes"),
        ])
        XCTAssertEqual(duplicateTabsResult.map(\.title), ["Untitled"])

        // 5. Two separate minimized tab groups at the same frame remain 2 entries.
        let twoGroupsResult = AX.WindowTabGrouper.collapse([
            makeCandidate(id: 1, title: "Alpha", tabTitles: ["Alpha", "Beta"]),
            makeCandidate(id: 2, title: "Beta"),
            makeCandidate(id: 3, title: "One", tabTitles: ["One", "Two"]),
            makeCandidate(id: 4, title: "Two"),
        ])
        XCTAssertEqual(twoGroupsResult.map(\.title), ["Alpha", "One"])

        // 6. Non-minimized or different-frame windows are never absorbed.
        let nonMatchingResult = AX.WindowTabGrouper.collapse([
            makeCandidate(id: 1, title: "Alpha", tabTitles: ["Alpha", "Beta", "Gamma"]),
            makeCandidate(id: 2, title: "Beta", minimized: false, frame: baseFrame),
            makeCandidate(id: 3, title: "Gamma", minimized: true, frame: baseFrame.offsetBy(dx: 10, dy: 0)),
        ])
        XCTAssertEqual(nonMatchingResult.map(\.title), ["Alpha", "Beta", "Gamma"])
    }
}
