import GameCore
import SwiftUI

/// Fits the fixed 720 x 1200 field onto any screen: score above, room for the thumb below.
struct FieldLayout: Equatable {
    static let hudHeight: CGFloat = 60
    static let thumbZone: CGFloat = 60

    let size: CGSize
    /// Where the field sits, in points from the top-left of the screen.
    let field: CGRect

    /// Points per field unit.
    var scale: CGFloat { field.width / Rules.width }

    init(size: CGSize, safeArea: EdgeInsets) {
        self.size = size
        // iPhones with a Home button report no safe area at the top once the status bar is hidden.
        let top = max(safeArea.top, 14) + Self.hudHeight
        let room = max(1, size.height - top - safeArea.bottom - Self.thumbZone)
        let width = max(1, size.width - safeArea.leading - safeArea.trailing)
        let scale = max(0.05, min(width / Rules.width, room / Rules.height))
        let fieldSize = CGSize(width: Rules.width * scale, height: Rules.height * scale)
        field = CGRect(
            x: safeArea.leading + (width - fieldSize.width) / 2,
            y: top,
            width: fieldSize.width,
            height: fieldSize.height
        )
    }
}
