import Testing
@testable import BrowserCore

@Suite struct ProfileIconRowsTests {
    /// The sidebar's width without its 8 points of margin on each side.
    private func inner(_ sidebar: Double) -> Double { sidebar - 16 }

    @Test func fewProfilesStayInOneRow() {
        let rows = ProfileIconRows(count: 4, width: inner(240))
        #expect(rows.rows == 1)
        #expect(rows.columns == 4)
        #expect(rows.height == 28)
    }

    /// Six profiles, as an import from Arc with six spaces brings, didn't fit the default width.
    @Test func sixProfilesTakeTwoEvenRowsAtTheDefaultWidth() {
        let rows = ProfileIconRows(count: 6, width: inner(240))
        #expect(rows.rows == 2)
        #expect(rows.columns == 3)
        #expect(rows.height == 60)
    }

    @Test func aWiderSidebarGoesBackToOneRow() {
        #expect(ProfileIconRows(count: 6, width: inner(320)).rows == 1)
    }

    /// Every icon inside the sidebar and none over another, at every width it can have.
    @Test func everyIconFitsAtEveryWidth() {
        for sidebar in stride(from: BrowserSettings.sidebarWidths.lowerBound, through: BrowserSettings.sidebarWidths.upperBound, by: 5) {
            let width = inner(sidebar)
            for count in 1...40 {
                let rows = ProfileIconRows(count: count, width: width)
                let icons = (0..<count).map(rows.origin(of:)) + [rows.privateOrigin(width: width), rows.newProfileOrigin(width: width)]
                let outside = icons.contains {
                    $0.x < 0 || $0.x + ProfileIconRows.iconWidth > width || $0.y < 0 || $0.y + ProfileIconRows.iconHeight > rows.height
                }
                let overlapping = icons.indices.contains { a in
                    icons.indices.contains { b in
                        a < b && abs(icons[a].x - icons[b].x) < ProfileIconRows.iconWidth && abs(icons[a].y - icons[b].y) < ProfileIconRows.iconHeight
                    }
                }
                #expect(!outside && !overlapping, "\(count) profiles in a sidebar \(sidebar) points wide")
            }
        }
    }
}
