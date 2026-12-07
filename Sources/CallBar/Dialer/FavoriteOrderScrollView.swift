import AppKit

@MainActor
final class FavoriteDragHandle: NSImageView {
    private let favoriteID: UUID
    private var pressLocation = NSPoint.zero

    init(favorite: Favorite) {
        favoriteID = favorite.id
        super.init(frame: .zero)
        image = NSImage(systemSymbolName: "line.3.horizontal", accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: 13, weight: .medium))
        contentTintColor = .secondaryLabelColor
        toolTip = "Drag to reorder \(favorite.name)"
        setAccessibilityElement(false)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Use init(favorite:)") }

    override func resetCursorRects() {
        addCursorRect(bounds, cursor: .openHand)
    }

    override func mouseDown(with event: NSEvent) {
        pressLocation = event.locationInWindow
    }

    override func mouseDragged(with event: NSEvent) {
        let location = event.locationInWindow
        guard hypot(location.x - pressLocation.x, location.y - pressLocation.y) >= 4,
              let list = enclosingScrollView as? FavoriteOrderScrollView else { return }
        list.beginMove(id: favoriteID, from: pressLocation, event: event)
    }
}

@MainActor
final class FavoriteOrderScrollView: NSScrollView, NSDraggingSource {
    private static let dragType = NSPasteboard.PasteboardType("com.andriikym.callbar.favorite-reorder")

    private let rows: [(id: UUID, view: NSView)]
    private let onMove: (UUID, UUID?) -> Void
    private let insertionLine = NSBox()
    private var draggedRowIndex: Int?
    private var droppedIndex: Int?

    init(rows: [(id: UUID, view: NSView)], onMove: @escaping (UUID, UUID?) -> Void) {
        self.rows = rows
        self.onMove = onMove
        super.init(frame: .zero)
        configureListScrollView(self, rows: rows.map(\.view))
        registerForDraggedTypes([Self.dragType])
        insertionLine.boxType = .custom
        insertionLine.borderWidth = 0
        insertionLine.fillColor = PopoverPalette.blue
        insertionLine.isHidden = true
        insertionLine.setAccessibilityElement(false)
        documentView?.addSubview(insertionLine)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Use init(rows:onMove:)") }

    func beginMove(id: UUID, from pressLocation: NSPoint, event: NSEvent) {
        guard draggedRowIndex == nil, let index = rows.firstIndex(where: { $0.id == id }) else { return }
        let row = rows[index].view
        guard let preview = dragPreview(for: row) else { return }
        let token = NSPasteboardItem()
        token.setString("move", forType: Self.dragType)
        let item = NSDraggingItem(pasteboardWriter: token)
        let press = convert(pressLocation, from: nil)
        let pointer = convert(event.locationInWindow, from: nil)
        let rowFrame = convert(row.bounds, from: row)
        // Leave the leading edge of the insertion line visible beside the preview.
        let previewFrame = rowFrame.offsetBy(dx: pointer.x - press.x + 8, dy: pointer.y - press.y)
        item.setDraggingFrame(previewFrame, contents: preview)
        draggedRowIndex = index
        row.alphaValue = 0.35
        beginDraggingSession(with: [item], event: event, source: self)
    }

    private func dragPreview(for row: NSView) -> NSImage? {
        let bounds = row.bounds
        guard let bitmap = row.bitmapImageRepForCachingDisplay(in: bounds) else { return nil }
        row.cacheDisplay(in: bounds, to: bitmap)
        let snapshot = NSImage(size: bounds.size)
        snapshot.addRepresentation(bitmap)
        let appearance = row.effectiveAppearance

        return NSImage(size: bounds.size, flipped: false) { rect in
            appearance.performAsCurrentDrawingAppearance {
                let outline = NSBezierPath(roundedRect: rect.insetBy(dx: 0.5, dy: 0.5), xRadius: 8, yRadius: 8)
                PopoverPalette.panel.withAlphaComponent(0.92).setFill()
                outline.fill()
                NSGraphicsContext.saveGraphicsState()
                outline.addClip()
                snapshot.draw(in: rect)
                NSGraphicsContext.restoreGraphicsState()
                PopoverPalette.blue.withAlphaComponent(0.65).setStroke()
                outline.stroke()
            }
            return true
        }
    }

    func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
        context == .withinApplication ? .move : []
    }

    func draggingSession(_ session: NSDraggingSession, endedAt screenPoint: NSPoint, operation: NSDragOperation) {
        let source = draggedRowIndex
        let index = droppedIndex
        draggedRowIndex = nil
        droppedIndex = nil
        insertionLine.isHidden = true
        guard let source else { return }
        rows[source].view.alphaValue = 1
        guard operation == .move, let index else { return }
        onMove(rows[source].id, index < rows.count ? rows[index].id : nil)
    }

    override func wantsPeriodicDraggingUpdates() -> Bool { true }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        draggingUpdated(sender)
    }

    override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation {
        guard let document = documentView, accepts(sender) else {
            insertionLine.isHidden = true
            return []
        }
        scrollNearEdge(at: document.convert(sender.draggingLocation, from: nil), in: document)
        let index = insertionIndex(at: sender.draggingLocation, in: document)
        insertionLine.isHidden = isOriginalPosition(index)
        let y = index == rows.count ? document.bounds.maxY - 2 : frame(of: rows[index].view, in: document).minY
        insertionLine.frame = NSRect(x: 2, y: y - 1, width: max(0, document.bounds.width - 5), height: 2)
        return .move
    }

    override func draggingExited(_ sender: NSDraggingInfo?) {
        insertionLine.isHidden = true
    }

    override func prepareForDragOperation(_ sender: NSDraggingInfo) -> Bool {
        accepts(sender)
    }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        guard let document = documentView, accepts(sender) else { return false }
        let index = insertionIndex(at: sender.draggingLocation, in: document)
        if !isOriginalPosition(index) { droppedIndex = index }
        return true
    }

    private func accepts(_ sender: NSDraggingInfo) -> Bool {
        (sender.draggingSource as? FavoriteOrderScrollView) === self && draggedRowIndex != nil
            && contentView.bounds.contains(contentView.convert(sender.draggingLocation, from: nil))
    }

    private func insertionIndex(at windowPoint: NSPoint, in document: NSView) -> Int {
        let y = document.convert(windowPoint, from: nil).y
        return rows.firstIndex { y < frame(of: $0.view, in: document).midY } ?? rows.count
    }

    private func frame(of row: NSView, in document: NSView) -> NSRect {
        row.convert(row.bounds, to: document)
    }

    private func isOriginalPosition(_ index: Int) -> Bool {
        guard let source = draggedRowIndex else { return true }
        return index == source || index == source + 1
    }

    private func scrollNearEdge(at point: NSPoint, in document: NSView) {
        let visible = documentVisibleRect
        let edge: CGFloat = 22
        if point.y < visible.minY + edge {
            document.scroll(NSPoint(x: visible.minX, y: max(document.bounds.minY, visible.minY - 8)))
        } else if point.y > visible.maxY - edge {
            let bottom = max(document.bounds.minY, document.bounds.maxY - visible.height)
            document.scroll(NSPoint(x: visible.minX, y: min(bottom, visible.minY + 8)))
        }
    }
}
