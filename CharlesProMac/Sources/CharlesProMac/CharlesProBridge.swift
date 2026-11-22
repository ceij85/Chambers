import AppKit
import Foundation
import UniformTypeIdentifiers

@MainActor
final class CharlesProStore: ObservableObject {
    @Published var records: [DeferredLearningRecord] = []
    @Published var selectedRecordId: String?
    @Published var activeStage: WorkspaceStage = .doStage

    // Intake controls
    @Published var selectedSourceURL: URL?
    @Published var courseName: String = "1L Torts"
    @Published var policyMode: CoursePolicyMode = .studyOnly
    @Published var engineOption: LocalEngineOption = .mlx30b
    @Published var startPageText: String = ""
    @Published var endPageText: String = ""

    // Direct Ask Charles controls
    @Published var directPrompt: String = ""
    @Published var includeActiveCaseContext: Bool = true
    @Published var directMessages: [DirectDeskMessage] = []

    // Execution state
    @Published var isRunning: Bool = false
    @Published var statusLine: String = "Ready — offline-first local mode"
    @Published var errorBanner: String?

    // Socratic draft answers keyed by question_id
    @Published var draftAnswers: [String: String] = [:]

    let repoRoot: URL
    let labPythonPath = "/Users/cj/Documents/CharlesSaturdayLab/.venv/bin/python"
    let labHFCachePath = "/Users/cj/Documents/CharlesSaturdayLab/cache/huggingface"

    var selectedRecord: DeferredLearningRecord? {
        records.first(where: { $0.recordId == selectedRecordId })
    }

    init() {
        self.repoRoot = Self.locateRepoRoot()
        refreshSavedSessions()
    }

    private static func locateRepoRoot() -> URL {
        let fm = FileManager.default
        let candidates: [URL] = [
            URL(fileURLWithPath: fm.currentDirectoryPath),
            URL(fileURLWithPath: fm.currentDirectoryPath).deletingLastPathComponent(),
            URL(fileURLWithPath: "/Users/cj/Downloads/ParaLLMDuo_Charles_Autosave_Candidate_2026-11-18 (1)/CharlesPro")
        ]
        for dir in candidates {
            let cliFile = dir.appendingPathComponent("charles_pro/cli.py")
            if fm.fileExists(atPath: cliFile.path) {
                return dir
            }
        }
        return URL(fileURLWithPath: "/Users/cj/Downloads/ParaLLMDuo_Charles_Autosave_Candidate_2026-11-18 (1)/CharlesPro")
    }

    var sessionsDirectory: URL {
        repoRoot.appendingPathComponent("saved_sessions", isDirectory: true)
    }

    func refreshSavedSessions() {
        let fm = FileManager.default
        guard let files = try? fm.contentsOfDirectory(
            at: sessionsDirectory,
            includingPropertiesForKeys: [.contentModificationDateKey],
            options: [.skipsHiddenFiles]
        ) else {
            return
        }

        let decoder = JSONDecoder()
        var loaded: [DeferredLearningRecord] = []
        var decodeErrors: [String] = []

        for file in files where file.pathExtension.lowercased() == "json" {
            do {
                let data = try Data(contentsOf: file)
                let rec = try decoder.decode(DeferredLearningRecord.self, from: data)
                loaded.append(rec)
            } catch {
                decodeErrors.append("\(file.lastPathComponent): \(error.localizedDescription)")
            }
        }

        loaded.sort { $0.createdAt > $1.createdAt }
        self.records = loaded
        if selectedRecordId == nil || !loaded.contains(where: { $0.recordId == selectedRecordId }) {
            self.selectedRecordId = loaded.first?.recordId
        }
        if loaded.isEmpty && !decodeErrors.isEmpty {
            self.errorBanner = "Could not load saved sessions: \(decodeErrors.first ?? "")"
        }
    }

    func chooseSourceFile() {
        let panel = NSOpenPanel()
        panel.title = "Choose Case Opinion or Academic Reading"
        panel.message = "Select a PDF, Markdown, or plain text file for Charles Pro to analyze locally."
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.allowedContentTypes = [.pdf, .plainText, UTType(filenameExtension: "md") ?? .plainText]

        if panel.runModal() == .OK, let url = panel.url {
            selectedSourceURL = url
            errorBanner = nil
        }
    }

    func runAnalysis() {
        guard let sourceURL = selectedSourceURL else {
            errorBanner = "Select a PDF, Markdown, or text opinion first."
            return
        }
        if policyMode == .strictNoAI {
            errorBanner = "POLICY LOCKOUT: Strict No AI is active for \(courseName). Switch to Study Only, or use Ask Charles for general study tasks."
            return
        }

        errorBanner = nil
        isRunning = true
        statusLine = "Running \(engineOption.shortLabel) on \(sourceURL.lastPathComponent)..."

        let repo = repoRoot
        let chosenEngine = engineOption
        let chosenCourse = courseName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "1L Study" : courseName
        let chosenPolicy = policyMode.rawValue
        let startPage = Int(startPageText.trimmingCharacters(in: .whitespaces))
        let endPage = Int(endPageText.trimmingCharacters(in: .whitespaces))
        let pythonExec = chosenEngine == .offline ? "/usr/bin/python3" : labPythonPath
        let hfCache = labHFCachePath

        Task.detached(priority: .userInitiated) {
            var args = [
                "-m", "charles_pro.cli",
                "--source", sourceURL.path,
                "--course", chosenCourse,
                "--policy", chosenPolicy,
                "--engine", chosenEngine.engineArg,
                "--json"
            ]
            if let tier = chosenEngine.tierArg {
                args.append(contentsOf: ["--tier", tier])
            }
            if let sp = startPage, sp > 0 {
                args.append(contentsOf: ["--start-page", String(sp)])
            }
            if let ep = endPage, ep > 0 {
                args.append(contentsOf: ["--end-page", String(ep)])
            }

            let result = Self.executeCLI(
                pythonPath: pythonExec,
                arguments: args,
                workingDirectory: repo,
                hfCachePath: hfCache
            )

            await MainActor.run {
                self.isRunning = false
                if result.exitCode == 0 || result.exitCode == 1 {
                    self.refreshSavedSessions()
                    if let data = result.stdout.data(using: .utf8),
                       let summary = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                       let recId = summary["record_id"] as? String {
                        self.selectedRecordId = recId
                    }
                    self.activeStage = .doStage
                    self.statusLine = result.exitCode == 0
                        ? "Completed — deterministic verification passed."
                        : "Completed — review unverified citations in DO tab."
                } else {
                    let msg = result.stderr.trimmingCharacters(in: .whitespacesAndNewlines)
                    self.errorBanner = msg.isEmpty ? "Analysis failed (exit \(result.exitCode))." : msg
                    self.statusLine = "Stopped — see notice above."
                }
            }
        }
    }

    func sendDirectAsk() {
        let promptText = directPrompt.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !promptText.isEmpty else { return }

        directMessages.append(
            DirectDeskMessage(isUser: true, text: promptText, engineLabel: nil, timestamp: Date())
        )
        directPrompt = ""
        errorBanner = nil
        isRunning = true
        statusLine = "Charles (\(engineOption.shortLabel)) is responding..."

        let repo = repoRoot
        let chosenEngine = engineOption
        let pythonExec = chosenEngine == .offline ? "/usr/bin/python3" : labPythonPath
        let hfCache = labHFCachePath
        let contextRecId = includeActiveCaseContext ? selectedRecordId : nil

        Task.detached(priority: .userInitiated) {
            var args = [
                "-m", "charles_pro.cli",
                "--ask", promptText,
                "--engine", chosenEngine.engineArg
            ]
            if let tier = chosenEngine.tierArg {
                args.append(contentsOf: ["--tier", tier])
            }
            if let recId = contextRecId {
                args.append(contentsOf: ["--context-record", recId])
            }

            let result = Self.executeCLI(
                pythonPath: pythonExec,
                arguments: args,
                workingDirectory: repo,
                hfCachePath: hfCache
            )

            await MainActor.run {
                self.isRunning = false
                if result.exitCode == 0,
                   let data = result.stdout.data(using: .utf8),
                   let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                   let reply = obj["response"] as? String {
                    let eng = obj["engine"] as? String ?? chosenEngine.shortLabel
                    self.directMessages.append(
                        DirectDeskMessage(isUser: false, text: reply, engineLabel: eng, timestamp: Date())
                    )
                    self.statusLine = "Ready — offline-first local mode"
                } else {
                    let msg = result.stderr.trimmingCharacters(in: .whitespacesAndNewlines)
                    self.errorBanner = msg.isEmpty ? "Direct task failed (exit \(result.exitCode))." : msg
                    self.statusLine = "Stopped — see notice above."
                }
            }
        }
    }

    func submitSocraticAnswer(for question: SocraticQuestionDTO) {
        guard let record = selectedRecord else { return }
        let answer = draftAnswers[question.questionId] ?? ""
        isRunning = true
        statusLine = "Evaluating Socratic response..."
        errorBanner = nil

        let repo = repoRoot
        let recId = record.recordId
        let qId = question.questionId
        let hfCache = labHFCachePath

        Task.detached(priority: .userInitiated) {
            let args = [
                "-m", "charles_pro.cli",
                "--socratic-record", recId,
                "--question-id", qId,
                "--answer", answer
            ]
            let result = Self.executeCLI(
                pythonPath: "/usr/bin/python3",
                arguments: args,
                workingDirectory: repo,
                hfCachePath: hfCache
            )

            await MainActor.run {
                self.isRunning = false
                if result.exitCode == 0 {
                    self.refreshSavedSessions()
                    self.selectedRecordId = recId
                    self.statusLine = "Socratic turn saved to Deferred Learning record."
                } else {
                    let msg = result.stderr.trimmingCharacters(in: .whitespacesAndNewlines)
                    self.errorBanner = msg.isEmpty ? "Could not evaluate response." : msg
                    self.statusLine = "Evaluation failed."
                }
            }
        }
    }

    private nonisolated static func executeCLI(
        pythonPath: String,
        arguments: [String],
        workingDirectory: URL,
        hfCachePath: String
    ) -> (exitCode: Int32, stdout: String, stderr: String) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: pythonPath)
        process.arguments = arguments
        process.currentDirectoryURL = workingDirectory

        var env = ProcessInfo.processInfo.environment
        env["HF_HOME"] = hfCachePath
        env["HF_HUB_OFFLINE"] = "1"
        env["TRANSFORMERS_OFFLINE"] = "1"
        env["PYTHONUNBUFFERED"] = "1"
        process.environment = env

        let stdoutPipe = Pipe()
        let stderrPipe = Pipe()
        process.standardOutput = stdoutPipe
        process.standardError = stderrPipe

        do {
            try process.run()
            let outData = stdoutPipe.fileHandleForReading.readDataToEndOfFile()
            let errData = stderrPipe.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            return (
                process.terminationStatus,
                String(data: outData, encoding: .utf8) ?? "",
                String(data: errData, encoding: .utf8) ?? ""
            )
        } catch {
            return (-1, "", "Could not launch \(pythonPath): \(error.localizedDescription)")
        }
    }
}
