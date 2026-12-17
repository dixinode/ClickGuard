import AppKit
import UniformTypeIdentifiers

/// Per-app exclusions: add by choosing an .app, remove. The bundle ID is always shown
/// to tell apart apps with the same name.
@MainActor
final class ExclusionsWindowController: NSWindowController, NSTableViewDataSource, NSTableViewDelegate {
    private unowned let controller: AppController
    private let table = NSTableView()
    private let removeButton = NSButton(title: tr(.exclRemove), target: nil, action: nil)
    private var rows: [(name: String, id: String)] = []

    init(controller: AppController) {
        self.controller = controller
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 520, height: 340),
                              styleMask: [.titled, .closable, .resizable],
                              backing: .buffered, defer: false)
        window.title = tr(.exclTitle)
        window.isReleasedWhenClosed = false
        window.minSize = NSSize(width: 420, height: 260)
        super.init(window: window)
        build()
        reload()
    }

    required init?(coder: NSCoder) { fatalError() }

    private func build() {
        guard let content = window?.contentView else { return }

        let info = NSTextField(wrappingLabelWithString: tr(.exclInfo))
        info.font = NSFont.systemFont(ofSize: 12)
        info.textColor = .secondaryLabelColor

        let nameCol = NSTableColumn(identifier: .init("name"))
        nameCol.title = tr(.exclColApp)
        nameCol.width = 180
        let idCol = NSTableColumn(identifier: .init("id"))
        idCol.title = tr(.exclColID)
        idCol.width = 280
        table.addTableColumn(nameCol)
        table.addTableColumn(idCol)
        table.dataSource = self
        table.delegate = self
        table.usesAlternatingRowBackgroundColors = true
        table.allowsMultipleSelection = true

        let scroll = NSScrollView()
        scroll.documentView = table
        scroll.hasVerticalScroller = true
        scroll.borderType = .bezelBorder

        let addButton = NSButton(title: tr(.exclAdd), target: self, action: #selector(add))
        removeButton.target = self
        removeButton.action = #selector(remove)
        let buttons = NSStackView(views: [addButton, removeButton])

        let stack = NSStackView(views: [info, scroll, buttons])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 10
        stack.edgeInsets = NSEdgeInsets(top: 14, left: 16, bottom: 14, right: 16)
        stack.translatesAutoresizingMaskIntoConstraints = false
        content.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            stack.topAnchor.constraint(equalTo: content.topAnchor),
            stack.bottomAnchor.constraint(equalTo: content.bottomAnchor),
            scroll.widthAnchor.constraint(equalTo: stack.widthAnchor, constant: -32),
            info.widthAnchor.constraint(equalTo: stack.widthAnchor, constant: -32),
        ])
    }

    func present() {
        reload()
        if window?.isVisible != true { window?.center() }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }

    func reload() {
        rows = controller.exclusions.map { (Self.displayName(for: $0), $0) }
        table.reloadData()
        removeButton.isEnabled = !rows.isEmpty
    }

    private static func displayName(for bundleID: String) -> String {
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) {
            return FileManager.default.displayName(atPath: url.path).replacingOccurrences(of: ".app", with: "")
        }
        return tr(.exclNotInstalled)
    }

    @objc private func add() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.application]
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.prompt = tr(.exclPrompt)
        guard panel.runModal() == .OK else { return }
        var ids = controller.exclusions
        var skipped: [String] = []
        for url in panel.urls {
            guard let id = Bundle(url: url)?.bundleIdentifier else {
                skipped.append(url.lastPathComponent)
                continue
            }
            if id == Bundle.main.bundleIdentifier { continue }
            if !ids.contains(where: { $0.caseInsensitiveCompare(id) == .orderedSame }) { ids.append(id) }
        }
        controller.setExclusions(ids)
        if !skipped.isEmpty {
            let alert = NSAlert()
            alert.messageText = tr(.exclNoBundleID)
            alert.informativeText = skipped.joined(separator: ", ")
            alert.runModal()
        }
    }

    @objc private func remove() {
        let selected = table.selectedRowIndexes
        guard !selected.isEmpty else { return }
        let removeIDs = Set(selected.compactMap { $0 < rows.count ? rows[$0].id : nil })
        controller.setExclusions(controller.exclusions.filter { !removeIDs.contains($0) })
    }

    // MARK: - Table

    func numberOfRows(in tableView: NSTableView) -> Int { rows.count }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        let text = tableColumn?.identifier.rawValue == "id" ? rows[row].id : rows[row].name
        let field = NSTextField(labelWithString: text)
        field.lineBreakMode = .byTruncatingMiddle
        if tableColumn?.identifier.rawValue == "id" {
            field.font = NSFont.monospacedSystemFont(ofSize: 11, weight: .regular)
            field.isSelectable = true
        }
        return field
    }
}
