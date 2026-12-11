import AppKit
import SwiftUI

struct TreeOutlineView: NSViewRepresentable {
    @ObservedObject var store: BatchStore

    func makeCoordinator() -> Coordinator { Coordinator(store: store) }

    func makeNSView(context: Context) -> NSScrollView {
        let outline = NSOutlineView()
        outline.headerView = nil
        outline.rowHeight = 42
        outline.indentationPerLevel = 14
        outline.allowsMultipleSelection = false
        outline.style = .sourceList
        let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("tree"))
        column.resizingMask = .autoresizingMask
        outline.addTableColumn(column)
        outline.outlineTableColumn = column
        outline.dataSource = context.coordinator
        outline.delegate = context.coordinator
        let scroll = NSScrollView()
        scroll.documentView = outline
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.drawsBackground = false
        context.coordinator.outline = outline
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        guard context.coordinator.outline != nil else { return }
        let searchChanged = context.coordinator.lastSearchText != store.searchText
        if context.coordinator.lastFullRevision != store.fullTreeRevision || searchChanged {
            context.coordinator.lastFullRevision = store.fullTreeRevision
            context.coordinator.lastRevision = store.treeRevision
            context.coordinator.lastSearchText = store.searchText
            context.coordinator.reloadPreservingExpansion()
        } else if context.coordinator.lastRevision != store.treeRevision {
            context.coordinator.lastRevision = store.treeRevision
            if let id = store.lastChangedNodeID, let node = store.node(withID: id),
               let outline = context.coordinator.outline {
                let row = outline.row(forItem: node)
                if row >= 0 {
                    outline.reloadData(forRowIndexes: IndexSet(integer: row),
                                       columnIndexes: IndexSet(integersIn: 0..<outline.numberOfColumns))
                }
            } else {
                context.coordinator.outline?.reloadData()
            }
        }
    }

    @MainActor final class Coordinator: NSObject, NSOutlineViewDataSource, NSOutlineViewDelegate {
        let store: BatchStore
        weak var outline: NSOutlineView?
        var lastRevision = -1
        var lastFullRevision = -1
        var lastSearchText = ""
        private var expandedIDs = Set<UUID>()

        init(store: BatchStore) { self.store = store }

        func outlineView(_ outlineView: NSOutlineView, numberOfChildrenOfItem item: Any?) -> Int {
            store.visibleChildren(of: item as? BatchNode).count
        }

        func outlineView(_ outlineView: NSOutlineView, child index: Int, ofItem item: Any?) -> Any {
            store.visibleChildren(of: item as? BatchNode)[index]
        }

        func outlineView(_ outlineView: NSOutlineView, isItemExpandable item: Any) -> Bool {
            guard let node = item as? BatchNode else { return false }
            return node.kind == .folder && !store.visibleChildren(of: node).isEmpty
        }

        func outlineView(_ outlineView: NSOutlineView, viewFor tableColumn: NSTableColumn?, item: Any) -> NSView? {
            guard let node = item as? BatchNode else { return nil }
            let identifier = NSUserInterfaceItemIdentifier("PhotoTreeCell")
            let cell = (outlineView.makeView(withIdentifier: identifier, owner: self) as? TreeRowView) ?? TreeRowView()
            cell.identifier = identifier
            cell.configure(node: node, store: store)
            return cell
        }

        func outlineView(_ outlineView: NSOutlineView, shouldSelectItem item: Any) -> Bool {
            guard !store.isExporting, let node = item as? BatchNode else { return false }
            store.selectNode(node)
            return true
        }

        func outlineView(_ outlineView: NSOutlineView, itemForPersistentObject object: Any) -> Any? { nil }

        func outlineView(_ outlineView: NSOutlineView, shouldExpandItem item: Any) -> Bool {
            if let node = item as? BatchNode { expandedIDs.insert(node.id) }
            return true
        }

        func outlineView(_ outlineView: NSOutlineView, shouldCollapseItem item: Any) -> Bool {
            if let node = item as? BatchNode { expandedIDs.remove(node.id) }
            return true
        }

        func reloadPreservingExpansion() {
            guard let outline, let root = store.rootNode else { outline?.reloadData(); return }
            outline.reloadData()
            outline.expandItem(root)
            if store.searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                restoreExpansion(root)
            } else {
                expandVisibleFolders(root)
            }
            if let id = store.selectedNodeID, let selected = store.node(withID: id) {
                let row = outline.row(forItem: selected)
                if row >= 0 { outline.selectRowIndexes(IndexSet(integer: row), byExtendingSelection: false) }
            }
            outline.needsDisplay = true
        }

        @MainActor private func expandVisibleFolders(_ node: BatchNode) {
            guard let outline else { return }
            for child in store.visibleChildren(of: node) where child.kind == .folder {
                outline.expandItem(child)
                expandVisibleFolders(child)
            }
        }

        @MainActor private func restoreExpansion(_ node: BatchNode) {
            guard let outline else { return }
            for child in node.children where child.kind == .folder {
                if expandedIDs.contains(child.id) { outline.expandItem(child) }
                restoreExpansion(child)
            }
        }
    }
}

@MainActor private final class TreeRowView: NSTableCellView {
    private let checkbox = NSButton(checkboxWithTitle: "", target: nil, action: nil)
    private let thumbnail = NSImageView()
    private let title = NSTextField(labelWithString: "")
    private let detail = NSTextField(labelWithString: "")
    private weak var store: BatchStore?
    private var node: BatchNode?
    private var thumbnailURL: URL?
    private var thumbnailTask: Task<Void, Never>?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        checkbox.setButtonType(.switch)
        checkbox.target = self; checkbox.action = #selector(toggle)
        thumbnail.imageScaling = .scaleProportionallyUpOrDown
        thumbnail.wantsLayer = true
        thumbnail.layer?.cornerRadius = 4
        thumbnail.layer?.masksToBounds = true
        thumbnail.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([thumbnail.widthAnchor.constraint(equalToConstant: 30), thumbnail.heightAnchor.constraint(equalToConstant: 30)])
        title.font = .systemFont(ofSize: 12, weight: .medium)
        detail.font = .systemFont(ofSize: 10)
        detail.textColor = .secondaryLabelColor
        let texts = NSStackView(views: [title, detail])
        texts.orientation = .vertical; texts.alignment = .leading; texts.spacing = 1
        let stack = NSStackView(views: [checkbox, thumbnail, texts])
        stack.orientation = .horizontal; stack.alignment = .centerY; stack.spacing = 7
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 2),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -5),
            stack.centerYAnchor.constraint(equalTo: centerYAnchor)
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func configure(node: BatchNode, store: BatchStore) {
        self.node = node; self.store = store
        checkbox.isEnabled = !store.isExporting
        checkbox.state = store.checkState(node)
        if node.kind == .folder {
            thumbnailTask?.cancel(); thumbnailURL = nil
            thumbnail.image = NSImage(systemSymbolName: "folder", accessibilityDescription: "文件夹")
            title.stringValue = node.name
            detail.stringValue = "\(node.photoCount) 张"
        } else {
            title.stringValue = node.name
            let effectName = node.effect?.title ?? "待分配"
            let stateName: String = switch node.state {
            case .waiting: "待预览"
            case .previewing: "生成预览…"
            case .ready: "待导出"
            case .exporting: "导出中…"
            case .exported: "已导出"
            case .failed: "失败"
            case .blocked: "输出名冲突"
            }
            detail.stringValue = "\(effectName) · \(stateName)\(node.previewReviewed ? " · 已看" : "")"
            detail.toolTip = node.errorMessage
            if let url = node.url {
                if thumbnailURL != url {
                    thumbnailTask?.cancel()
                    thumbnailURL = url
                    thumbnail.image = NSImage(systemSymbolName: "photo", accessibilityDescription: "图片")
                    thumbnailTask = Task { [weak self, weak store] in
                    guard let store else { return }
                    let image = try? await store.thumbnails.thumbnail(for: url)
                    guard self?.node?.id == node.id else { return }
                    self?.thumbnail.image = image ?? NSImage(systemSymbolName: "exclamationmark.triangle", accessibilityDescription: "缩略图不可用")
                    }
                }
            }
        }
    }

    @objc private func toggle() {
        guard let node else { return }
        store?.toggleChecked(node)
    }
}
