import SwiftUI
import AppKit
import UniformTypeIdentifiers

struct EngineEvent: Decodable {
    let event: String
    let photos: Int?
    let videos: Int?
    let done: Int?
    let total: Int?
    let message: String?
}

struct ReqItem: Identifiable {
    let id = UUID()
    let name: String
    let detail: String
    let installed: Bool
}

struct VisualEffectBlur: NSViewRepresentable {
    var material: NSVisualEffectView.Material
    var blendingMode: NSVisualEffectView.BlendingMode

    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = material
        view.blendingMode = blendingMode
        view.state = .active
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {
        nsView.material = material
        nsView.blendingMode = blendingMode
    }
}

struct SelectableLogView: NSViewRepresentable {
    let text: String
    let textColor: NSColor
    let backgroundColor: NSColor

    func makeNSView(context: Context) -> NSScrollView {
        let scroll = NSScrollView()
        scroll.hasVerticalScroller = true
        scroll.hasHorizontalScroller = false
        scroll.drawsBackground = true
        scroll.backgroundColor = backgroundColor
        scroll.borderType = .noBorder

        let tv = NSTextView()
        tv.isEditable = false
        tv.isSelectable = true
        tv.allowsUndo = false
        tv.usesFindBar = true
        tv.drawsBackground = true
        tv.backgroundColor = backgroundColor
        tv.textColor = textColor
        tv.font = NSFont.monospacedSystemFont(ofSize: 11, weight: .regular)
        tv.textContainerInset = NSSize(width: 10, height: 10)
        tv.isVerticallyResizable = true
        tv.isHorizontallyResizable = false
        tv.autoresizingMask = [.width]
        tv.textContainer?.widthTracksTextView = true
        tv.string = text

        scroll.documentView = tv
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        guard let tv = scroll.documentView as? NSTextView else { return }
        if tv.string != text {
            let prevLen = tv.string.count
            let sel = tv.selectedRange()
            tv.string = text
            tv.textColor = textColor
            tv.font = NSFont.monospacedSystemFont(ofSize: 11, weight: .regular)
            if sel.length > 0, sel.location + sel.length <= text.utf16.count {
                tv.setSelectedRange(sel)
            } else if text.count > prevLen {
                tv.scrollRangeToVisible(NSRange(location: text.utf16.count, length: 0))
            }
        }
    }
}

final class CadenceController: ObservableObject {
    @Published var folderPath: String = ""
    @Published var sortOrder: String = "photos_first"
    @Published var namePrefix: String = ""
    @Published var statusText: String = "Ready"
    @Published var isRunning: Bool = false
    @Published var showLiveLog: Bool = false
    @Published var showRequirements: Bool = false
    @Published var isInstallingReqs: Bool = false
    @Published var reqItems: [ReqItem] = []
    @Published var progress: Double = 0.0
    @Published var logs: [String] = []
    @Published var isDropTargeted: Bool = false
    @Published var copiedToast: Bool = false

    init() {
        refreshRequirements()
    }

    var sortOrderLabel: String {
        switch sortOrder {
        case "videos_first": return "Videos First"
        case "mixed": return "Mixed"
        default: return "Photos First"
        }
    }

    private func findBrew() -> String? {
        for c in ["/opt/homebrew/bin/brew", "/usr/local/bin/brew"] {
            if FileManager.default.isExecutableFile(atPath: c) { return c }
        }
        return nil
    }

    private func findFfmpeg() -> String? {
        for c in ["/opt/homebrew/bin/ffmpeg", "/usr/local/bin/ffmpeg"] {
            if FileManager.default.isExecutableFile(atPath: c) { return c }
        }
        return nil
    }

    private func findPython() -> String {
        for c in ["/opt/homebrew/bin/python3", "/usr/local/bin/python3", "/Library/Frameworks/Python.framework/Versions/Current/bin/python3"] {
            if FileManager.default.isExecutableFile(atPath: c) { return c }
        }
        return "/usr/bin/python3"
    }

    func copyLogsToClipboard() {
        let joined = logs.joined(separator: "\n")
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(joined, forType: .string)
        copiedToast = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.4) {
            self.copiedToast = false
        }
    }

    func refreshRequirements() {
        reqItems = [
            ReqItem(name: "sips", detail: "Image conversion & resize", installed: FileManager.default.isExecutableFile(atPath: "/usr/bin/sips")),
            ReqItem(name: "Python 3", detail: "Engine runtime", installed: FileManager.default.isExecutableFile(atPath: findPython())),
            ReqItem(name: "Homebrew", detail: "Package manager", installed: findBrew() != nil),
            ReqItem(name: "ffmpeg", detail: "Video to MP4 conversion", installed: findFfmpeg() != nil)
        ]
    }

    func openFullDiskAccessSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles") {
            NSWorkspace.shared.open(url)
        }
    }

    func installMissingRequirements() {
        guard !isInstallingReqs else { return }
        isInstallingReqs = true
        showLiveLog = true
        logs.append("[REQ] Checking & installing missing requirements...")

        DispatchQueue.global(qos: .userInitiated).async {
            let script = """
            set -e
            BREW=""
            for b in /opt/homebrew/bin/brew /usr/local/bin/brew; do
              if [ -x "$b" ]; then BREW="$b"; break; fi
            done
            if [ -z "$BREW" ]; then
              NONINTERACTIVE=1 /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
              for b in /opt/homebrew/bin/brew /usr/local/bin/brew; do
                if [ -x "$b" ]; then BREW="$b"; break; fi
              done
            fi
            if [ -n "$BREW" ]; then
              "$BREW" update
              if ! "$BREW" list --versions ffmpeg >/dev/null 2>&1; then
                "$BREW" install ffmpeg
              fi
            else
              exit 1
            fi
            """
            let proc = Process()
            proc.executableURL = URL(fileURLWithPath: "/bin/zsh")
            proc.arguments = ["-c", script]
            let pipe = Pipe()
            proc.standardOutput = pipe
            proc.standardError = pipe
            let handle = pipe.fileHandleForReading
            handle.readabilityHandler = { fh in
                let chunk = fh.availableData
                guard !chunk.isEmpty, let str = String(data: chunk, encoding: .utf8) else { return }
                for line in str.split(separator: "\n") {
                    let raw = String(line).trimmingCharacters(in: .whitespacesAndNewlines)
                    if !raw.isEmpty { DispatchQueue.main.async { self.logs.append(raw) } }
                }
            }
            do {
                try proc.run()
                proc.waitUntilExit()
                DispatchQueue.main.async {
                    self.statusText = proc.terminationStatus == 0 ? "Requirements Ready" : "Requirements Failed"
                }
            } catch {
                DispatchQueue.main.async { self.statusText = "Requirements Failed" }
            }
            handle.readabilityHandler = nil
            DispatchQueue.main.async {
                self.isInstallingReqs = false
                self.refreshRequirements()
            }
        }
    }

    private func resourceDir() -> String {
        Bundle.main.resourceURL?.path ?? ""
    }

    private func enginePath() -> String {
        (resourceDir() as NSString).appendingPathComponent("cadence_engine.py")
    }

    func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.showsHiddenFiles = false
        panel.treatsFilePackagesAsDirectories = true
        panel.prompt = "Select"
        let cloud = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/CloudStorage")
        if let items = try? FileManager.default.contentsOfDirectory(at: cloud, includingPropertiesForKeys: [.isDirectoryKey]),
           let drive = items.first(where: { $0.lastPathComponent.hasPrefix("GoogleDrive-") }) {
            let myDrive = drive.appendingPathComponent("My Drive")
            panel.directoryURL = FileManager.default.fileExists(atPath: myDrive.path) ? myDrive : drive
        }
        if panel.runModal() == .OK, let url = panel.url {
            setFolder(url.path)
        }
    }

    func setFolder(_ path: String) {
        folderPath = path
        scanFolder(path: path)
    }

    func scanFolder(path: String) {
        guard !path.isEmpty else { return }
        DispatchQueue.global(qos: .userInitiated).async {
            let proc = Process()
            proc.executableURL = URL(fileURLWithPath: self.findPython())
            var env = ProcessInfo.processInfo.environment
            env["PYTHONPATH"] = self.resourceDir()
            proc.environment = env
            proc.arguments = [self.enginePath(), "scan", path]
            let pipe = Pipe()
            proc.standardOutput = pipe
            proc.standardError = Pipe()
            do {
                try proc.run()
                let data = pipe.fileHandleForReading.readDataToEndOfFile()
                proc.waitUntilExit()
                if let text = String(data: data, encoding: .utf8) {
                    for line in text.split(separator: "\n") {
                        if let ev = try? JSONDecoder().decode(EngineEvent.self, from: Data(line.utf8)), ev.event == "scan" {
                            DispatchQueue.main.async {
                                self.statusText = "Ready • \(ev.photos ?? 0) photos, \(ev.videos ?? 0) videos"
                            }
                        }
                    }
                }
            } catch {}
        }
    }

    func startProcessing() {
        guard !isRunning else { return }
        let trimmed = folderPath.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, FileManager.default.fileExists(atPath: trimmed) else {
            statusText = "Select a valid folder first"
            return
        }
        let alert = NSAlert()
        alert.messageText = "Confirm Processing"
        alert.informativeText = "Original files will be permanently deleted on successful conversion. Continue?"
        alert.addButton(withTitle: "Continue")
        alert.addButton(withTitle: "Cancel")
        if alert.runModal() != .alertFirstButtonReturn { return }

        isRunning = true
        progress = 0.0
        statusText = "Processing..."
        logs.append("Started: \(trimmed)")

        DispatchQueue.global(qos: .userInitiated).async {
            let proc = Process()
            proc.executableURL = URL(fileURLWithPath: self.findPython())
            var env = ProcessInfo.processInfo.environment
            env["PYTHONPATH"] = self.resourceDir()
            proc.environment = env
            proc.arguments = [self.enginePath(), "run", trimmed, self.sortOrder, self.namePrefix]
            let pipe = Pipe()
            proc.standardOutput = pipe
            proc.standardError = pipe
            let handle = pipe.fileHandleForReading
            handle.readabilityHandler = { fh in
                let chunk = fh.availableData
                guard !chunk.isEmpty, let str = String(data: chunk, encoding: .utf8) else { return }
                for line in str.split(separator: "\n") {
                    if let ev = try? JSONDecoder().decode(EngineEvent.self, from: Data(line.utf8)) {
                        DispatchQueue.main.async {
                            if ev.event == "log", let msg = ev.message {
                                self.logs.append(msg)
                            } else if ev.event == "progress" {
                                self.progress = min(1.0, Double(ev.done ?? 0) / Double(max(1, ev.total ?? 1)))
                            } else if ev.event == "done" {
                                self.progress = 1.0
                                self.statusText = "Completed"
                                self.logs.append("DONE.")
                            } else if ev.event == "error", let msg = ev.message {
                                self.statusText = "Failed"
                                self.logs.append("[ERROR] \(msg)")
                            }
                        }
                    } else {
                        let raw = String(line).trimmingCharacters(in: .whitespacesAndNewlines)
                        if !raw.isEmpty { DispatchQueue.main.async { self.logs.append(raw) } }
                    }
                }
            }
            do {
                try proc.run()
                proc.waitUntilExit()
            } catch {
                DispatchQueue.main.async { self.statusText = "Failed" }
            }
            handle.readabilityHandler = nil
            DispatchQueue.main.async {
                self.isRunning = false
                if self.statusText == "Processing..." { self.statusText = "Ready" }
            }
        }
    }
}

struct CadenceView: View {
    @StateObject private var ctrl = CadenceController()
    private let mintAccent = Color(red: 0.48, green: 0.88, blue: 0.68)
    private let panelBg = Color(red: 0.08, green: 0.16, blue: 0.13).opacity(0.68)
    private let inputBg = Color(red: 0.04, green: 0.09, blue: 0.07).opacity(0.76)
    private let borderColor = Color(red: 0.48, green: 0.88, blue: 0.68).opacity(0.24)
    private let sideControlWidth: CGFloat = 140
    private let controlHeight: CGFloat = 38

    var body: some View {
        ZStack {
            VisualEffectBlur(material: .hudWindow, blendingMode: .behindWindow).ignoresSafeArea()
            Color(red: 0.05, green: 0.12, blue: 0.09).opacity(0.64).ignoresSafeArea()
            VStack(spacing: 0) {
                HStack(alignment: .center, spacing: 14) {
                    if let res = Bundle.main.resourceURL,
                       let img = NSImage(contentsOfFile: res.appendingPathComponent("logo.png").path) {
                        Image(nsImage: img).resizable().aspectRatio(contentMode: .fit)
                            .frame(width: 52, height: 52)
                            .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Cadence").font(.system(size: 23, weight: .bold)).foregroundColor(Color(red: 0.93, green: 0.97, blue: 0.95))
                        Text("Rhythm in every frame.").font(.system(size: 12.5)).foregroundColor(Color(red: 0.56, green: 0.69, blue: 0.62))
                    }
                    Spacer()
                    HStack(spacing: 8) {
                        Button(action: {
                            ctrl.refreshRequirements()
                            withAnimation(.easeInOut(duration: 0.16)) { ctrl.showRequirements.toggle() }
                        }) {
                            Text("Requirements")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundColor(ctrl.showRequirements ? mintAccent : Color(red: 0.82, green: 0.92, blue: 0.87))
                                .padding(.horizontal, 10).padding(.vertical, 5)
                                .background(panelBg)
                                .clipShape(Capsule())
                                .overlay(Capsule().stroke(ctrl.showRequirements ? mintAccent : borderColor, lineWidth: 1))
                        }.buttonStyle(.plain)
                        Text("v1.0")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(Color(red: 0.65, green: 0.78, blue: 0.71))
                            .padding(.horizontal, 8).padding(.vertical, 4)
                            .background(inputBg)
                            .clipShape(Capsule())
                            .overlay(Capsule().stroke(borderColor, lineWidth: 1))
                    }
                }
                .padding(.horizontal, 22).padding(.top, 26).padding(.bottom, 16)
                .background(Color(red: 0.07, green: 0.15, blue: 0.12).opacity(0.56))

                Rectangle().fill(borderColor).frame(height: 1)

                VStack(alignment: .leading, spacing: 12) {
                    if ctrl.showRequirements {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text("Requirements").font(.system(size: 12, weight: .semibold)).foregroundColor(Color(red: 0.93, green: 0.97, blue: 0.95))
                                Spacer()
                                Button(action: ctrl.openFullDiskAccessSettings) {
                                    Text("Full Disk Access").font(.system(size: 11, weight: .semibold)).foregroundColor(Color(red: 0.80, green: 0.90, blue: 0.85))
                                }.buttonStyle(.plain)
                                Button(action: ctrl.installMissingRequirements) {
                                    Text(ctrl.isInstallingReqs ? "Installing..." : "Install Missing")
                                        .font(.system(size: 11, weight: .bold))
                                        .foregroundColor(Color(red: 0.05, green: 0.14, blue: 0.10))
                                        .padding(.horizontal, 10).padding(.vertical, 4)
                                        .background(mintAccent)
                                        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                                }.buttonStyle(.plain).disabled(ctrl.isInstallingReqs)
                            }
                            ForEach(ctrl.reqItems) { item in
                                HStack(spacing: 8) {
                                    Circle().fill(item.installed ? mintAccent : Color.orange).frame(width: 7, height: 7)
                                    Text(item.name).font(.system(size: 11.5, weight: .semibold)).foregroundColor(Color(red: 0.93, green: 0.97, blue: 0.95))
                                    Text("— \(item.detail)").font(.system(size: 11)).foregroundColor(Color(red: 0.56, green: 0.69, blue: 0.62))
                                    Spacer()
                                    Text(item.installed ? "OK" : "Missing").font(.system(size: 10.5, weight: .bold)).foregroundColor(item.installed ? mintAccent : Color.orange)
                                }
                            }
                        }
                        .padding(12).background(inputBg)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(borderColor, lineWidth: 1))
                    }

                    HStack(spacing: 10) {
                        HStack(spacing: 8) {
                            Image(systemName: "folder.fill").font(.system(size: 12)).foregroundColor(Color(red: 0.54, green: 0.66, blue: 0.60))
                            TextField("Select a folder...", text: $ctrl.folderPath)
                                .textFieldStyle(.plain).font(.system(size: 12.5)).foregroundColor(Color(red: 0.93, green: 0.97, blue: 0.95))
                        }
                        .padding(.horizontal, 12)
                        .frame(maxWidth: .infinity)
                        .frame(height: controlHeight)
                        .background(inputBg)
                        .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).stroke(ctrl.isDropTargeted ? mintAccent : borderColor, lineWidth: 1))
                        .onDrop(of: [.fileURL], isTargeted: $ctrl.isDropTargeted) { providers in
                            guard let item = providers.first else { return false }
                            _ = item.loadObject(ofClass: URL.self) { url, _ in
                                guard let url else { return }
                                var isDir: ObjCBool = false
                                if FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir), isDir.boolValue {
                                    DispatchQueue.main.async { ctrl.setFolder(url.path) }
                                }
                            }
                            return true
                        }
                        Button(action: ctrl.chooseFolder) {
                            Text("Choose Folder")
                                .font(.system(size: 12.5, weight: .semibold))
                                .foregroundColor(Color(red: 0.93, green: 0.97, blue: 0.95))
                                .frame(width: sideControlWidth, height: controlHeight)
                                .background(panelBg)
                                .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).stroke(borderColor, lineWidth: 1))
                        }.buttonStyle(.plain)
                    }

                    HStack(spacing: 10) {
                        HStack(spacing: 8) {
                            Image(systemName: "textformat").font(.system(size: 12)).foregroundColor(Color(red: 0.54, green: 0.66, blue: 0.60))
                            TextField("Prefix (optional, e.g. Photo)", text: $ctrl.namePrefix)
                                .textFieldStyle(.plain)
                                .font(.system(size: 12.5))
                                .foregroundColor(Color(red: 0.93, green: 0.97, blue: 0.95))
                        }
                        .padding(.horizontal, 12)
                        .frame(maxWidth: .infinity)
                        .frame(height: controlHeight)
                        .background(inputBg)
                        .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).stroke(borderColor, lineWidth: 1))

                        Menu {
                            Button("Photos First") { ctrl.sortOrder = "photos_first" }
                            Button("Videos First") { ctrl.sortOrder = "videos_first" }
                            Button("Mixed") { ctrl.sortOrder = "mixed" }
                        } label: {
                            HStack(spacing: 6) {
                                Text(ctrl.sortOrderLabel)
                                    .font(.system(size: 12.5, weight: .semibold))
                                    .foregroundColor(Color(red: 0.93, green: 0.97, blue: 0.95))
                                Spacer(minLength: 4)
                                Image(systemName: "chevron.down")
                                    .font(.system(size: 10, weight: .semibold))
                                    .foregroundColor(Color(red: 0.65, green: 0.78, blue: 0.71))
                            }
                            .padding(.horizontal, 12)
                            .frame(width: sideControlWidth, height: controlHeight)
                            .background(panelBg)
                            .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).stroke(borderColor, lineWidth: 1))
                        }
                        .menuStyle(.borderlessButton)
                        .menuIndicator(.hidden)
                        .frame(width: sideControlWidth, height: controlHeight)
                    }

                    Button(action: ctrl.startProcessing) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 10, style: .continuous).fill(mintAccent).frame(height: 48).shadow(color: mintAccent.opacity(0.28), radius: 14, y: 4)
                            Text(ctrl.isRunning ? "Processing..." : "Start").font(.system(size: 14, weight: .bold)).foregroundColor(Color(red: 0.05, green: 0.14, blue: 0.10))
                        }
                    }.buttonStyle(.plain).disabled(ctrl.isRunning)

                    HStack {
                        Circle().fill(mintAccent).frame(width: 8, height: 8)
                        Text(ctrl.statusText).font(.system(size: 12)).foregroundColor(Color(red: 0.56, green: 0.69, blue: 0.62))
                        Spacer()
                        if ctrl.showLiveLog {
                            Button(action: ctrl.copyLogsToClipboard) {
                                Text(ctrl.copiedToast ? "Copied" : "Copy Log")
                                    .font(.system(size: 11.5, weight: .semibold))
                                    .foregroundColor(ctrl.copiedToast ? mintAccent : Color(red: 0.85, green: 0.93, blue: 0.89))
                                    .padding(.horizontal, 10).padding(.vertical, 6).background(panelBg)
                                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                    .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(borderColor, lineWidth: 1))
                            }.buttonStyle(.plain)
                        }
                        Button(action: { withAnimation(.easeInOut(duration: 0.18)) { ctrl.showLiveLog.toggle() } }) {
                            HStack(spacing: 6) {
                                Image(systemName: ctrl.showLiveLog ? "chevron.down" : "waveform.path.ecg").font(.system(size: 11, weight: .semibold))
                                Text("Live Log").font(.system(size: 12, weight: .semibold))
                            }
                            .foregroundColor(ctrl.showLiveLog ? mintAccent : Color(red: 0.93, green: 0.97, blue: 0.95))
                            .padding(.horizontal, 12).padding(.vertical, 6).background(panelBg)
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(ctrl.showLiveLog ? mintAccent : borderColor, lineWidth: 1))
                        }.buttonStyle(.plain)
                    }

                    if ctrl.showLiveLog {
                        SelectableLogView(
                            text: ctrl.logs.joined(separator: "\n"),
                            textColor: NSColor(calibratedRed: 0.48, green: 0.88, blue: 0.68, alpha: 1.0),
                            backgroundColor: NSColor(calibratedRed: 0.04, green: 0.09, blue: 0.07, alpha: 0.84)
                        )
                        .frame(height: 165)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(borderColor, lineWidth: 1))
                    }
                }.padding(22)
            }
        }
        .frame(width: 650, height: (ctrl.showRequirements ? 130 : 0) + (ctrl.showLiveLog ? 515 : 325))
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    var window: NSWindow!
    func applicationDidFinishLaunching(_ notification: Notification) {
        let mainMenu = NSMenu()
        let appMenuItem = NSMenuItem()
        mainMenu.addItem(appMenuItem)
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "Quit Cadence", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appMenuItem.submenu = appMenu
        NSApp.mainMenu = mainMenu

        window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 650, height: 325),
            styleMask: [.titled, .closable, .miniaturizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.center()
        window.title = "Cadence"
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.isMovableByWindowBackground = true
        window.backgroundColor = .clear
        window.appearance = NSAppearance(named: .darkAqua)
        window.contentView = NSHostingView(rootView: CadenceView())
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.setActivationPolicy(.regular)
app.delegate = delegate
app.run()
