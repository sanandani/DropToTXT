import SwiftUI
import UniformTypeIdentifiers
import AppKit

@main
struct DropToTXTApp: App {
    var body: some Scene {
        WindowGroup { ContentView() }
            .windowResizability(.contentSize)
    }
}

struct ContentView: View {
    @AppStorage("outputFolder") private var outputFolder = ""
    @AppStorage("outputFolderBookmark") private var outputFolderBookmark = Data()
    @AppStorage("pythonPath") private var pythonPath = ""
    @AppStorage("scriptPath") private var scriptPath = ""
    @State private var audioURL: URL?
    @State private var isRunning = false
    @State private var status = "Drop an M4A recording here to begin."
    @State private var progress = ""
    @State private var elapsed = 0
    @State private var timer: Timer?
    @State private var process: Process?
    @State private var exportedURL: URL?
    @State private var errorMessage: String?

    private var validDependencies: Bool {
        FileManager.default.isExecutableFile(atPath: pythonPath) && FileManager.default.isReadableFile(atPath: scriptPath)
    }

    var body: some View {
        VStack(spacing: 20) {
            HStack {
                Image(systemName: "waveform").font(.system(size: 24, weight: .semibold)).foregroundColor(.accentColor)
                VStack(alignment: .leading, spacing: 2) {
                    Text("DropToTXT").font(.title2.bold())
                    Text("Local interview transcription").foregroundStyle(.secondary)
                }
                Spacer()
            }
            .padding(.bottom, 2)

            dropArea
                .onDrop(of: [UTType.fileURL], isTargeted: nil, perform: acceptDrop)

            HStack {
                Button("Browse…", systemImage: "folder") { chooseAudio() }
                Spacer()
                if let audioURL { Text(audioURL.lastPathComponent).lineLimit(1).foregroundStyle(.secondary) }
            }

            HStack {
                VStack(alignment: .leading, spacing: 5) {
                    Text("Output folder").font(.caption).foregroundStyle(.secondary)
                    Text(outputFolder.isEmpty ? "Choose where transcripts are saved" : outputFolder)
                        .lineLimit(1).truncationMode(.middle)
                }
                Spacer()
                Button("Choose…", systemImage: "folder.badge.gearshape") { chooseOutput() }
            }
            .padding(12).background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 10))

            HStack(spacing: 10) {
                if isRunning { ProgressView().controlSize(.small) }
                VStack(alignment: .leading, spacing: 3) {
                    Text(status)
                    if isRunning { Text(progress.isEmpty ? "Elapsed \(formatTime(elapsed))" : progress).font(.caption).foregroundStyle(.secondary) }
                }
                Spacer()
                if let exportedURL {
                    Button("Reveal in Finder", systemImage: "magnifyingglass") { NSWorkspace.shared.activateFileViewerSelecting([exportedURL]) }
                }
            }
            .frame(minHeight: 34)

            HStack {
                if !validDependencies {
                    Button("Locate Python…") { chooseDependency(isScript: false) }
                    Button("Locate script…") { chooseDependency(isScript: true) }
                }
                Spacer()
                Button("Transcribe", systemImage: "text.bubble") { startTranscription() }
                    .buttonStyle(.borderedProminent)
                    .disabled(audioURL == nil || outputFolder.isEmpty || isRunning || !validDependencies)
            }
        }
        .padding(24)
        .frame(width: 560)
        .onAppear {
            if pythonPath.isEmpty { pythonPath = NSHomeDirectory() + "/whisper-env/bin/python" }
            if scriptPath.isEmpty {
                scriptPath = NSHomeDirectory() + "/Projects/Interview experiences/mlx-whisper-long/skills/mlx-whisper-long/scripts/transcribe_long.py"
            }
            restoreOutputFolder()
        }
        .alert("Transcription error", isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
            Button("OK", role: .cancel) { errorMessage = nil }
        } message: { Text(errorMessage ?? "") }
    }

    private var dropArea: some View {
        VStack(spacing: 10) {
            Image(systemName: "arrow.down.doc").font(.system(size: 34)).foregroundStyle(.secondary)
            Text("Drop an .m4a recording").font(.headline)
            Text("Up to 2 hours · processed locally on this Mac").font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, minHeight: 160)
        .background(Color.accentColor.opacity(0.06), in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(style: StrokeStyle(lineWidth: 1, dash: [6])).foregroundStyle(.tertiary))
    }

    private func chooseAudio() {
        let panel = NSOpenPanel(); panel.allowedContentTypes = [UTType(filenameExtension: "m4a") ?? .audio]; panel.allowsMultipleSelection = false
        if panel.runModal() == .OK { audioURL = panel.url }
    }

    private func chooseOutput() {
        let panel = NSOpenPanel(); panel.canChooseDirectories = true; panel.canChooseFiles = false; panel.canCreateDirectories = true
        if panel.runModal() == .OK, let url = panel.url {
            outputFolder = url.path
            outputFolderBookmark = (try? url.bookmarkData(options: .withSecurityScope, includingResourceValuesForKeys: nil, relativeTo: nil)) ?? Data()
        }
    }

    private func chooseDependency(isScript: Bool) {
        let panel = NSOpenPanel(); panel.canChooseFiles = true; panel.canChooseDirectories = false
        if panel.runModal() == .OK, let url = panel.url {
            if isScript { scriptPath = url.path } else { pythonPath = url.path }
        }
    }

    private func acceptDrop(_ providers: [NSItemProvider]) -> Bool {
        guard let provider = providers.first else { return false }
        _ = provider.loadObject(ofClass: URL.self) { url, _ in
            DispatchQueue.main.async {
                guard let url, url.pathExtension.lowercased() == "m4a" else {
                    errorMessage = "Choose an .m4a audio recording."; return
                }
                audioURL = url
            }
        }
        return true
    }

    private func restoreOutputFolder() {
        guard !outputFolderBookmark.isEmpty else { return }
        var stale = false
        if let url = try? URL(resolvingBookmarkData: outputFolderBookmark, options: .withSecurityScope, relativeTo: nil, bookmarkDataIsStale: &stale) {
            outputFolder = url.path
            if stale {
                outputFolderBookmark = (try? url.bookmarkData(options: .withSecurityScope, includingResourceValuesForKeys: nil, relativeTo: nil)) ?? Data()
            }
        }
    }

    private func startTranscription() {
        guard let audioURL else { return }
        guard FileManager.default.isReadableFile(atPath: audioURL.path) else { errorMessage = "This recording cannot be read. Check its permissions or choose another M4A file."; return }
        guard validDependencies else { errorMessage = "Python or the long-form transcription script is missing. Use the Locate buttons to select them."; return }
        let pythonBin = URL(fileURLWithPath: pythonPath).deletingLastPathComponent().path
        let mlxWhisperPath = URL(fileURLWithPath: pythonBin).appendingPathComponent("mlx_whisper").path
        guard FileManager.default.isExecutableFile(atPath: mlxWhisperPath) else {
            errorMessage = "The mlx_whisper command was not found beside the selected Python interpreter:\n\n\(mlxWhisperPath)\n\nChoose the Python interpreter from the environment where mlx-whisper is installed, usually ~/whisper-env/bin/python."
            return
        }
        let output = URL(fileURLWithPath: outputFolder, isDirectory: true)
        let scoped = output.startAccessingSecurityScopedResource()
        guard FileManager.default.isWritableFile(atPath: output.path) else {
            if scoped { output.stopAccessingSecurityScopedResource() }
            errorMessage = "The selected output folder is not writable. Choose another folder and try again."; return
        }
        let base = audioURL.deletingPathExtension().lastPathComponent
        let staging = FileManager.default.temporaryDirectory.appendingPathComponent("DropToTXT-\(UUID().uuidString)", isDirectory: true)
        do { try FileManager.default.createDirectory(at: staging, withIntermediateDirectories: true) }
        catch {
            if scoped { output.stopAccessingSecurityScopedResource() }
            errorMessage = "Could not create temporary output folder: \(error.localizedDescription)"; return
        }

        let task = Process(); task.executableURL = URL(fileURLWithPath: pythonPath)
        task.arguments = [scriptPath, audioURL.path, "--model", "mlx-community/whisper-large-v3-turbo", "--output-dir", staging.path, "--output-format", "txt"]
        task.currentDirectoryURL = URL(fileURLWithPath: scriptPath).deletingLastPathComponent()
        var env = ProcessInfo.processInfo.environment
        env["PATH"] = "\(pythonBin):/opt/homebrew/bin:/opt/homebrew/sbin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin"
        env["PYTHONUNBUFFERED"] = "1"; task.environment = env
        let pipe = Pipe(); task.standardOutput = pipe; task.standardError = pipe
        var outputBuffer = Data()
        pipe.fileHandleForReading.readabilityHandler = { handle in
            let data = handle.availableData
            guard !data.isEmpty else { return }
            outputBuffer.append(data)
            while let newline = outputBuffer.firstIndex(of: 10) {
                let lineData = outputBuffer.prefix(upTo: newline)
                outputBuffer.removeSubrange(...newline)
                guard let line = String(data: lineData, encoding: .utf8) else { continue }
                DispatchQueue.main.async {
                    if line.contains("Splitting") { progress = "Preparing audio chunks…" }
                    else if line.contains("segment(s)") || line.contains("Segment ") || line.contains("Merging") {
                        progress = line.trimmingCharacters(in: .whitespaces)
                    } else if line.localizedCaseInsensitiveContains("ffmpeg") || line.localizedCaseInsensitiveContains("no such file") || line.localizedCaseInsensitiveContains("traceback") {
                        progress = line.trimmingCharacters(in: .whitespaces)
                    }
                }
            }
        }
        isRunning = true; status = "Transcribing locally…"; progress = ""; elapsed = 0; exportedURL = nil
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { _ in elapsed += 1 }
        process = task
        task.terminationHandler = { finished in
            pipe.fileHandleForReading.readabilityHandler = nil
            if scoped { output.stopAccessingSecurityScopedResource() }
            if !outputBuffer.isEmpty, let tail = String(data: outputBuffer, encoding: .utf8), !tail.isEmpty {
                DispatchQueue.main.async { progress = tail.trimmingCharacters(in: .whitespacesAndNewlines) }
            }
            DispatchQueue.main.async {
                timer?.invalidate(); timer = nil; isRunning = false; process = nil
                let generated = staging.appendingPathComponent(base + ".txt")
                if finished.terminationStatus == 0, FileManager.default.fileExists(atPath: generated.path) {
                    do {
                        let finalURL = uniqueURL(folder: output, name: base)
                        try FileManager.default.moveItem(at: generated, to: finalURL)
                        exportedURL = finalURL; status = "Transcript saved successfully."
                    } catch { errorMessage = "Transcription finished, but the TXT could not be saved: \(error.localizedDescription)"; status = "Export failed." }
                } else {
                    status = "Transcription failed."
                    errorMessage = "The long-form engine could not transcribe this recording. Check that mlx-whisper and FFmpeg are installed in the selected environment, then try again.\n\n\(progress)"
                }
                try? FileManager.default.removeItem(at: staging)
            }
        }
        do { try task.run() } catch {
            isRunning = false; timer?.invalidate(); timer = nil
            errorMessage = "Could not launch Python. Verify the interpreter path and dependencies. \(error.localizedDescription)"
        }
    }

    private func uniqueURL(folder: URL, name: String) -> URL {
        var candidate = folder.appendingPathComponent(name).appendingPathExtension("txt")
        var n = 2
        while FileManager.default.fileExists(atPath: candidate.path) {
            candidate = folder.appendingPathComponent("\(name) (\(n))").appendingPathExtension("txt"); n += 1
        }
        return candidate
    }

    private func formatTime(_ seconds: Int) -> String { String(format: "%02d:%02d", seconds / 3600, (seconds % 3600) / 60) }
}
