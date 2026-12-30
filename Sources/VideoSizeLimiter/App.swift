import AppKit
import SwiftUI
import UniformTypeIdentifiers
import VideoSizeCore

@MainActor
final class AppModel: ObservableObject {
    enum Stage { case intake, reading, size, working, done }
    @Published var stage: Stage = .intake { didSet { resize?(stage) } }
    @Published var source: URL?
    @Published var info: MediaInfo?
    @Published private(set) var sourceSize: String?
    @Published var target = "50"
    @Published var format: OutputFormat = .instagramAndMessenger
    @Published var commands: [CommandInvocation] = []
    @Published var commandsExpanded = false {
        didSet {
            if oldValue != commandsExpanded && (stage == .working || stage == .done) { resize?(stage) }
        }
    }
    @Published var error: String?
    @Published var progress = 0.0
    @Published var status = ""
    @Published var output: URL?
    @Published private(set) var suggestion: URL? {
        didSet {
            if stage == .done && (suggestion == nil) != (oldValue == nil) {
                resize?(stage)
            }
        }
    }
    private var clipboardChange: Int?
    var resize: ((Stage) -> Void)?
    var finished: (() -> Void)?
    private var cancellation: Cancellation?
    var busy: Bool { stage == .working || stage == .reading }
    var targetValid: Bool { (try? Compressor.targetBytes(megabytes: target)) != nil }

    func choose() {
        guard !busy else { return }
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.prompt = "Choose video"
        if panel.runModal() == .OK, let url = panel.url { select(url) }
    }

    func refreshSuggestion(from board: NSPasteboard = .general) {
        guard stage == .intake || stage == .done else { return }
        let change = board.changeCount
        if clipboardChange == change {
            if let suggestion, !VideoClipboard.canSuggest(suggestion) { dismissSuggestion() }
            return
        }
        clipboardChange = change
        suggestion = VideoClipboard.suggestion(from: board)
    }

    func dismissSuggestion() { suggestion = nil }

    func paste() {
        guard !busy else { return }
        guard let url = VideoClipboard.fileURL(from: .general) else {
            error = "Copy a video file in Finder or copy its full file path, then paste again."
            return
        }
        select(url)
    }

    func select(_ url: URL) {
        guard !busy else { return }
        guard url.isFileURL, FileManager.default.isReadableFile(atPath: url.path) else {
            suggestion = nil
            error = "This file cannot be read. Choose a local video file."; return
        }
        error = nil; output = nil; commands = []; target = "50"; source = url; stage = .reading
        suggestion = nil
        let token = Cancellation(); cancellation = token
        Task {
            do {
                let media = try await Task.detached { try Compressor(tools: Tools.discover()).probe(url, cancellation: token) }.value
                info = media; stage = .size
            } catch is CancellationError { source = nil; info = nil; stage = .intake }
            catch { self.error = error.localizedDescription; source = nil; info = nil; stage = .intake }
            cancellation = nil
        }
    }

    func compress() {
        guard let source, stage == .size else { return }
        do {
            let bytes = try Compressor.targetBytes(megabytes: target)
            let tools = try Tools.discover()
            let format = self.format
            let token = Cancellation(); cancellation = token
            commandsExpanded = false
            sourceSize = Self.sizeLabel(for: source)
            error = nil; commands = []; progress = 0; status = "Reading video…"; stage = .working
            let directory = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Documents/Videos", isDirectory: true)
            Task { [self] in
                do {
                    let result = try await Task.detached { [weak self] in
                        try Compressor(tools: tools).compress(source: source, targetBytes: bytes, directory: directory, format: format, cancellation: token, commandStarted: { command in
                            Task { @MainActor [weak self] in self?.commands.append(command) }
                        }) { update in
                            Task { @MainActor [weak self] in
                                guard self?.stage == .working else { return }
                                self?.progress = update.fraction; self?.status = update.message
                            }
                        }
                    }.value
                    output = result; stage = .done
                    finished?()
                } catch is CancellationError { stage = .size; status = "" }
                catch { self.error = error.localizedDescription; stage = .size }
                cancellation = nil
            }
        } catch { self.error = error.localizedDescription }
    }

    static func sizeLabel(for url: URL) -> String? {
        guard let bytes = try? url.resolvingSymlinksInPath().resourceValues(forKeys: [.fileSizeKey]).fileSize else { return nil }
        let megabytes = Double(bytes) / 1_000_000
        return String(format: megabytes < 1 ? "%.3f MB" : "%.1f MB", megabytes)
    }

    func cancel() { cancellation?.cancel(); status = "Cancelling…" }
    func reset() {
        guard !busy else { return }
        source = nil; info = nil; output = nil; commands = []; target = "50"; error = nil; stage = .intake
        refreshSuggestion()
    }
    func reveal() { if let output { NSWorkspace.shared.activateFileViewerSelecting([output]) } }
}

struct ContentView: View {
    static let historyHeight: CGFloat = 210
    @ObservedObject var model: AppModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var dragOver = false
    @FocusState private var sizeFocused: Bool
    private let accent = Color.accentColor
    var body: some View {
        VStack(spacing: 20) {
            switch model.stage {
            case .intake:
                if let url = model.suggestion { suggestionCard(url) }
                VStack(spacing: 14) {
                    if model.suggestion == nil {
                        Image(systemName: "film.stack").font(.system(size: 44, weight: .light)).foregroundStyle(accent)
                        Text("Make room for your video").font(.system(size: 22, weight: .semibold))
                        Text("Drop a video here").font(.title3)
                        Text("Set a size limit and choose an output format.").foregroundStyle(.secondary)
                    } else {
                        Text("Or drop a video here").font(.headline)
                        Button("Choose another video…", action: model.choose).keyboardShortcut("o").buttonStyle(.link)
                    }
                }
                .frame(maxWidth: .infinity).padding(.vertical, 28)
                .background(accent.opacity(dragOver ? 0.14 : 0.035), in: RoundedRectangle(cornerRadius: 16))
                .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(accent.opacity(dragOver ? 0.8 : 0.25), style: StrokeStyle(lineWidth: 1.5, dash: [6, 5])))
                if model.suggestion == nil {
                    HStack(spacing: 12) {
                        Button("Choose video…", action: model.choose).keyboardShortcut("o").buttonStyle(.borderedProminent)
                        Button("Paste video", action: model.paste)
                    }
                    Text("Copy a file in Finder, then press ⌘V").font(.caption).foregroundStyle(.secondary)
                }
            case .reading:
                ProgressView().controlSize(.small)
                Text("Reading video…").foregroundStyle(.secondary)
                Button("Cancel", action: model.cancel)
            case .size:
                fileHeader
                VStack(alignment: .leading, spacing: 10) {
                    Text("Maximum file size").font(.headline)
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        TextField("50", text: $model.target).textFieldStyle(.plain)
                            .font(.system(size: 38, weight: .medium, design: .rounded))
                            .focused($sizeFocused).onSubmit { if model.targetValid { model.compress() } }
                            .accessibilityLabel("Maximum file size in megabytes")
                        Text("MB").font(.title2).foregroundStyle(.secondary)
                    }
                    Divider()
                    Picker("Output format", selection: $model.format) {
                        Text("Instagram & Messenger").tag(OutputFormat.instagramAndMessenger)
                        Text("Keep original format").tag(OutputFormat.original)
                    }
                    Text(model.format == .instagramAndMessenger ? "MP4 · H.264 video · AAC audio" : "Original container, codec, and tracks")
                        .font(.caption).foregroundStyle(.secondary)
                    Text("Saves to ~/Documents/Videos").font(.caption).foregroundStyle(.secondary)
                }
                HStack {
                    Button("Back", action: model.reset).keyboardShortcut(.escape, modifiers: [])
                    Spacer()
                    Button("Compress video", action: model.compress).buttonStyle(.borderedProminent)
                        .keyboardShortcut(.defaultAction).disabled(!model.targetValid)
                }
            case .working:
                HStack {
                    fileHeader
                    Text("\(model.target) MB limit").font(.callout).foregroundStyle(.secondary)
                        .lineLimit(1).layoutPriority(1)
                }
                VStack(spacing: 10) {
                    FramePress(progress: model.progress, from: model.sourceSize, to: "≤ \(model.target) MB")
                        .animation(reduceMotion ? nil : .linear(duration: 0.4), value: model.progress)
                    HStack {
                        Text(model.status).font(.callout)
                        Spacer()
                        Text(model.progress, format: .percent.precision(.fractionLength(0)))
                            .font(.headline).monospacedDigit().accessibilityHidden(true)
                    }
                }
                commandSection
            case .done:
                HStack(spacing: 8) {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(.green).accessibilityHidden(true)
                    Text("Your video is ready")
                }.font(.title2.weight(.semibold))
                if let output = model.output { ResultCard(url: output) }
                HStack {
                    Button("Show in Finder", action: model.reveal)
                    Spacer()
                    Button("Compress another", action: model.reset)
                }
                if let url = model.suggestion { suggestionCard(url) }
                if !model.commands.isEmpty { commandSection }
            }
            if let error = model.error {
                ScrollView { Text(error).font(.callout).foregroundStyle(.red).frame(maxWidth: .infinity, alignment: .leading).textSelection(.enabled) }
                    .frame(maxHeight: 100)
            }
        }
        .padding(28)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.regularMaterial)
        .onChange(of: model.stage) { _, stage in if stage == .size { sizeFocused = true } }
        .onDrop(of: [UTType.fileURL.identifier], isTargeted: $dragOver) { providers in
            guard !model.busy, let provider = providers.first else { return false }
            _ = provider.loadObject(ofClass: URL.self) { url, _ in
                if let url { Task { @MainActor in model.select(url) } }
            }
            return true
        }
    }
    private func suggestionCard(_ url: URL) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Use the video on your clipboard?").font(.title3.weight(.semibold))
            HStack(spacing: 12) {
                Image(systemName: "video.fill").font(.title).foregroundStyle(accent).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(url.lastPathComponent).font(.headline).lineLimit(1).truncationMode(.middle)
                    Text((url.deletingLastPathComponent().path as NSString).abbreviatingWithTildeInPath)
                        .font(.caption).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                }
            }.help(url.path)
            HStack {
                Button("Dismiss", action: model.dismissSuggestion).keyboardShortcut(.cancelAction)
                Spacer()
                Button("Use video") { model.select(url) }
                    .buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction)
            }
        }
        .padding(18)
        .background(.background.opacity(0.55), in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(.quaternary))
    }

    private var commandSection: some View {
        VStack(spacing: 12) {
            Divider()
            DisclosureGroup(isExpanded: $model.commandsExpanded) {
                commandPanel
            } label: {
                Text("FFmpeg commands").frame(height: 24)
            }
            .overlay(alignment: .topTrailing) {
                if model.stage == .working {
                    Button("Cancel", action: model.cancel).keyboardShortcut(.escape, modifiers: [])
                }
            }
        }
    }

    private var commandPanel: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Spacer()
                Text("Flags").foregroundStyle(.blue).fontWeight(.semibold)
                Text("Values").foregroundStyle(.orange)
                Button("Copy all") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(model.commands.map(\.shellCommand).joined(separator: "\n"), forType: .string)
                }.disabled(model.commands.isEmpty)
            }.font(.caption)
            ScrollViewReader { scroll in
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        if model.commands.isEmpty {
                            Text("Waiting for FFmpeg…").foregroundStyle(.secondary)
                        }
                        ForEach(Array(model.commands.enumerated()), id: \.offset) { index, command in
                            VStack(alignment: .leading, spacing: 6) {
                                Text("Command \(index + 1)" + (index == model.commands.count - 1 && model.stage == .working ? " · latest" : ""))
                                    .font(.caption).foregroundStyle(.secondary)
                                Text(highlighted(command))
                                    .font(.system(size: 12, design: .monospaced))
                                    .textSelection(.enabled)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }.id(index)
                        }
                    }.frame(maxWidth: .infinity, alignment: .leading).padding(12)
                }
                .onChange(of: model.commands.count, initial: true) { _, count in
                    if count > 0 { scroll.scrollTo(count - 1, anchor: .top) }
                }
            }
            .background(.background.opacity(0.65), in: RoundedRectangle(cornerRadius: 8))
        }
        .frame(height: Self.historyHeight)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("FFmpeg command history")
    }

    private func highlighted(_ command: CommandInvocation) -> AttributedString {
        var result = AttributedString()
        for (index, token) in command.tokens.enumerated() {
            let separator = index == 0 ? "" : (token.role == .flag || token.role == .path ? "\n  " : " ")
            var part = AttributedString(separator + CommandInvocation.shellQuote(token.text))
            switch token.role {
            case .flag: part.foregroundColor = .blue; part.font = .system(size: 12, weight: .semibold, design: .monospaced)
            case .value: part.foregroundColor = .orange
            case .executable: part.foregroundColor = .primary; part.font = .system(size: 12, weight: .semibold, design: .monospaced)
            case .path: part.foregroundColor = .orange
            }
            result += part
        }
        return result
    }

    private var fileHeader: some View {
        HStack(spacing: 12) {
            Image(systemName: "video.fill").font(.title2).foregroundStyle(accent)
            VStack(alignment: .leading, spacing: 4) {
                Text(model.source?.lastPathComponent ?? "Video").font(.headline).lineLimit(1).truncationMode(.middle)
                if let info = model.info, let video = info.video {
                    Text("\((video.codec_name ?? "Video").uppercased()) · \(video.width ?? 0) × \(video.height ?? 0) · \(Int(info.duration.rounded())) sec")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 0)
        }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    let model = AppModel()
    var window: NSWindow!
    private var keyMonitor: Any?
    private var lastQuitKeyPress: TimeInterval?
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        buildMenu()
        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 460, height: 380), styleMask: [.titled, .closable, .miniaturizable], backing: .buffered, defer: false)
        window.title = "Video Size Limiter"
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.contentView = NSHostingView(rootView: ContentView(model: model))
        model.resize = { [weak self] stage in
            guard let self, let window = self.window else { return }
            let showsCommands = stage == .working || (stage == .done && !model.commands.isEmpty)
            let height: CGFloat
            switch stage {
            case .intake: height = 380
            case .reading: height = 290
            case .size: height = 352
            case .working: height = 380
            case .done: height = (model.suggestion == nil ? 290 : 460) + (showsCommands ? 48 : 0)
            }
            let width: CGFloat = showsCommands ? 484 : (stage == .intake ? 460 : 420)
            let historyHeight: CGFloat = showsCommands && model.commandsExpanded ? ContentView.historyHeight : 0
            let size = NSSize(width: width, height: height + historyHeight + (model.error == nil ? 0 : 110))
            var frame = window.frame
            let content = window.frameRect(forContentRect: NSRect(origin: .zero, size: size)).size
            frame.origin.y += frame.height - content.height
            frame.size = content
            if let screen = window.screen {
                frame.origin.y = max(frame.origin.y, screen.visibleFrame.minY)
            }
            window.setFrame(frame, display: true, animate: true)
        }
        model.finished = { [weak self] in
            // Bring the result into view without taking keyboard focus from the current app.
            guard let window = self?.window else { return }
            if window.isMiniaturized { window.deminiaturize(nil) } else { window.orderFrontRegardless() }
        }
        window.center(); window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, self.window.isKeyWindow else { return event }
            let modifiers = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
            if modifiers.isEmpty, event.charactersIgnoringModifiers == "q" {
                guard !event.isARepeat else { return nil }
                if let previous = self.lastQuitKeyPress, event.timestamp - previous <= 1 {
                    NSApp.terminate(nil)
                } else {
                    self.lastQuitKeyPress = event.timestamp
                }
                return nil
            }
            self.lastQuitKeyPress = nil
            if modifiers == .command,
               event.charactersIgnoringModifiers == "v", self.model.stage == .intake || self.model.stage == .done {
                self.model.paste(); return nil
            }
            return event
        }
    }
    func windowDidResignKey(_ notification: Notification) { lastQuitKeyPress = nil }
    func applicationDidBecomeActive(_ notification: Notification) {
        model.refreshSuggestion()
    }
    func application(_ application: NSApplication, open urls: [URL]) {
        guard let url = urls.first else { return }
        if model.busy {
            // Keep the current job running while the new video opens independently.
            let configuration = NSWorkspace.OpenConfiguration()
            configuration.createsNewApplicationInstance = true
            NSWorkspace.shared.open([url], withApplicationAt: Bundle.main.bundleURL, configuration: configuration) { _, error in
                if let error {
                    Task { @MainActor in
                        NSAlert(error: error).runModal()
                    }
                }
            }
            return
        }
        model.select(url)
        if window?.isMiniaturized == true { window?.deminiaturize(nil) }
        window?.makeKeyAndOrderFront(nil)
    }
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        window.makeKeyAndOrderFront(nil)
        if sender.isActive { model.refreshSuggestion() }
        return true
    }
    func applicationWillTerminate(_ notification: Notification) { model.cancel() }
    private func buildMenu() {
        let menu = NSMenu()
        let appItem = NSMenuItem(); menu.addItem(appItem)
        let appMenu = NSMenu(); appItem.submenu = appMenu
        appMenu.addItem(withTitle: "About Video Size Limiter", action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: "")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Quit Video Size Limiter", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        let fileItem = NSMenuItem(); menu.addItem(fileItem)
        let file = NSMenu(title: "File"); fileItem.submenu = file
        let open = file.addItem(withTitle: "Open video…", action: #selector(openVideo), keyEquivalent: "o"); open.target = self
        file.addItem(withTitle: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        let editItem = NSMenuItem(); menu.addItem(editItem)
        let edit = NSMenu(title: "Edit"); editItem.submenu = edit
        for (title, selector, key) in [("Undo", "undo:", "z"), ("Cut", "cut:", "x"), ("Copy", "copy:", "c"), ("Paste", "paste:", "v"), ("Select All", "selectAll:", "a")] {
            edit.addItem(withTitle: title, action: Selector(selector), keyEquivalent: key)
        }
        NSApp.mainMenu = menu
    }
    @objc func openVideo() { model.choose() }
}

@main
enum VideoSizeLimiterApp {
    @MainActor static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }
}
