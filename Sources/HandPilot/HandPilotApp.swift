import SwiftUI
import AVFoundation
import Vision
import Speech
import ApplicationServices
import Carbon.HIToolbox

@main
struct HandPilotApp: App {
    @StateObject private var controller = HandPilotController()

    var body: some Scene {
        WindowGroup {
            ControlPanel(controller: controller)
                .frame(minWidth: 390, minHeight: 520)
        }
        .commands {
            CommandGroup(replacing: .newItem) { }
        }
    }
}

@MainActor
final class HandPilotController: ObservableObject {
    @Published var isRunning = false
    @Published var cameraReady = false
    @Published var accessibilityReady = AXIsProcessTrusted()
    @Published var status = "Ready when you are"
    @Published var lastCommand = "—"
    @Published var handDetected = false
    @Published var pointerPosition = "Move your index finger to see the pointer"
    @Published var updateStatus = "Checking for updates…"

    let camera = HandCamera()
    private let voice = VoiceCommands()
    private var lastPinch = Date.distantPast
    private var previousPoint: CGPoint?
    private var previousTime = Date()
    private var pinchDown = false

    func start() async {
        guard !isRunning else { return }
        status = "Requesting permissions…"
        let cameraGranted = await camera.requestAccess()
        let microphoneGranted = await requestMicrophone()
        guard cameraGranted, microphoneGranted else {
            status = "Allow Camera and Microphone in System Settings"
            return
        }
        camera.onHand = { [weak self] point, pinch, detected in
            Task { @MainActor in self?.handleHand(point: point, pinch: pinch, detected: detected) }
        }
        camera.start()
        voice.onCommand = { [weak self] command in Task { @MainActor in self?.runVoice(command) } }
        await voice.start()
        accessibilityReady = AXIsProcessTrusted()
        isRunning = true
        status = accessibilityReady ? "Listening and tracking" : "Enable Accessibility to control other apps"
    }

    func checkForUpdates() async {
        let url = URL(string: "https://github.com/Willsavage67/HandPilot/releases/download/latest/HandPilot-macOS.zip")!
        var head = URLRequest(url: url)
        head.httpMethod = "HEAD"
        do {
            let (_, response) = try await URLSession.shared.data(for: head)
            guard let response = response as? HTTPURLResponse, response.statusCode == 200 else {
                updateStatus = "Update check unavailable"
                return
            }
            let marker = response.value(forHTTPHeaderField: "ETag") ?? response.value(forHTTPHeaderField: "Last-Modified") ?? "latest"
            let defaults = UserDefaults.standard
            guard defaults.string(forKey: "downloadedUpdateMarker") != marker else {
                updateStatus = "Up to date"
                return
            }
            let (temporaryURL, _) = try await URLSession.shared.download(from: url)
            let downloads = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask)[0]
            let destination = downloads.appendingPathComponent("HandPilot-macOS.zip")
            try? FileManager.default.removeItem(at: destination)
            try FileManager.default.moveItem(at: temporaryURL, to: destination)
            defaults.set(marker, forKey: "downloadedUpdateMarker")
            updateStatus = "New build downloaded to Downloads"
        } catch {
            updateStatus = "Update check unavailable"
        }
    }

    func stop() {
        camera.stop()
        voice.stop()
        releaseMouse()
        isRunning = false
        handDetected = false
        status = "Paused — your apps stay in control"
    }

    func requestAccessibility() {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        AXIsProcessTrustedWithOptions(options)
        status = "Enable HandPilot in Privacy & Security → Accessibility, then return here"
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 2_000_000_000)
            accessibilityReady = AXIsProcessTrusted()
            if accessibilityReady { status = isRunning ? "Listening and tracking" : "Accessibility is ready" }
        }
    }

    private func requestMicrophone() async -> Bool {
        await withCheckedContinuation { continuation in
            AVCaptureDevice.requestAccess(for: .audio) { continuation.resume(returning: $0) }
        }
    }

    private func handleHand(point: CGPoint, pinch: Bool, detected: Bool) {
        handDetected = detected
        guard isRunning else { return }
        if detected {
            let screen = NSScreen.screens.first?.frame ?? .zero
            let eventPoint = CGPoint(x: point.x * screen.width, y: (1 - point.y) * screen.height)
            pointerPosition = "Pointer: \(Int(eventPoint.x)), \(Int(eventPoint.y))"
            guard accessibilityReady else { return }
            postMouse(.mouseMoved, at: eventPoint)
            if pinch && !pinchDown {
                postMouse(.leftMouseDown, at: eventPoint)
                pinchDown = true
            } else if !pinch && pinchDown {
                postMouse(.leftMouseUp, at: eventPoint)
                pinchDown = false
            }
        } else if pinchDown {
            releaseMouse()
        }
    }

    private func runVoice(_ command: String) {
        lastCommand = command
        guard accessibilityReady else { status = "Enable Accessibility to use voice actions"; return }
        switch command {
        case "click": click(count: 1)
        case "double click": click(count: 2)
        case "right click": postMouse(.rightMouseDown, at: currentMouse()); postMouse(.rightMouseUp, at: currentMouse())
        case "scroll up": scroll(4)
        case "scroll down": scroll(-4)
        case "pause": stop()
        case "resume": Task { await start() }
        case "swipe left": key(CGKeyCode(kVK_LeftArrow), modifiers: [.maskControl])
        case "swipe right": key(CGKeyCode(kVK_RightArrow), modifiers: [.maskControl])
        default: status = "Try: click, double click, right click, scroll up/down, swipe left/right, pause"
        }
    }

    private func click(count: Int) {
        let point = currentMouse()
        for _ in 0..<count { postMouse(.leftMouseDown, at: point); postMouse(.leftMouseUp, at: point) }
    }
    private func scroll(_ amount: Int32) {
        CGEvent(scrollWheelEvent2Source: nil, units: .line, wheelCount: 1, wheel1: amount, wheel2: 0, wheel3: 0)?.post(tap: .cghidEventTap)
    }
    private func currentMouse() -> CGPoint { CGEvent(source: nil)?.location ?? .zero }
    private func postMouse(_ type: CGEventType, at point: CGPoint) {
        let button: CGMouseButton = (type == .rightMouseDown || type == .rightMouseUp) ? .right : .left
        CGEvent(mouseEventSource: nil, mouseType: type, mouseCursorPosition: point, mouseButton: button)?.post(tap: .cghidEventTap)
    }
    private func releaseMouse() {
        if pinchDown { postMouse(.leftMouseUp, at: currentMouse()); pinchDown = false }
    }
    private func key(_ key: CGKeyCode, modifiers: CGEventFlags) {
        let down = CGEvent(keyboardEventSource: nil, virtualKey: key, keyDown: true)
        let up = CGEvent(keyboardEventSource: nil, virtualKey: key, keyDown: false)
        down?.flags = modifiers; up?.flags = modifiers
        down?.post(tap: .cghidEventTap); up?.post(tap: .cghidEventTap)
    }
}

struct ControlPanel: View {
    @ObservedObject var controller: HandPilotController
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 12) {
                Image(systemName: "hand.draw.fill").font(.system(size: 26)).foregroundStyle(.indigo)
                VStack(alignment: .leading, spacing: 2) {
                    Text("HandPilot").font(.title2.bold())
                    Text("A hands-free sidekick for your Mac").font(.subheadline).foregroundStyle(.secondary)
                }
                Spacer()
            }
            Divider()
            HStack {
                Circle().fill(controller.isRunning ? .green : .gray).frame(width: 9, height: 9)
                Text(controller.status).font(.callout)
                Spacer()
                if controller.isRunning {
                    Button("Pause") { controller.stop() }.keyboardShortcut(.escape)
                } else {
                    Button("Start") { Task { await controller.start() } }.buttonStyle(.borderedProminent)
                }
            }
            HStack(spacing: 10) {
                Label(controller.handDetected ? "Hand found" : "No hand", systemImage: "hand.raised")
                Spacer()
                Label(controller.lastCommand, systemImage: "mic")
            }.font(.caption).foregroundStyle(.secondary)
            HStack(spacing: 8) {
                Image(systemName: "cursorarrow")
                Text(controller.pointerPosition).monospacedDigit()
                Spacer()
            }
            .font(.caption)
            .foregroundStyle(controller.handDetected ? .indigo : .secondary)
            .padding(.vertical, 7)
            .padding(.horizontal, 10)
            .background(.quaternary, in: RoundedRectangle(cornerRadius: 8))
            GroupBox("Try these together") {
                VStack(alignment: .leading, spacing: 8) {
                    command("Move index finger", "Move the pointer across any app")
                    command("Pinch thumb and index", "Click, or hold a pinch to drag")
                    command("“Click” / “double click”", "Click wherever the pointer is")
                    command("“Scroll up” / “scroll down”", "Scroll the active window")
                    command("“Swipe left” / “swipe right”", "Switch macOS desktops")
                    command("“Pause”", "Immediately stop tracking and listening")
                }.padding(.vertical, 4)
            }
            GroupBox("One-time setup") {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Allow Camera, Microphone, and Speech Recognition when prompted.")
                    Text("For system-wide control, allow HandPilot under System Settings → Privacy & Security → Accessibility.")
                    Button("Request Accessibility access") { controller.requestAccessibility() }
                }.font(.caption).frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 4)
            }
            Text(controller.updateStatus)
                .font(.caption2)
                .foregroundStyle(.secondary)
            Spacer(minLength: 0)
            Text("Hand position stays on your Mac. Keep this window nearby to pause at any time.")
                .font(.caption2).foregroundStyle(.secondary)
        }
        .padding(20)
        .task { await controller.checkForUpdates() }
    }
    private func command(_ title: String, _ detail: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title).font(.callout.weight(.medium)).frame(width: 180, alignment: .leading)
            Text(detail).font(.caption).foregroundStyle(.secondary)
        }
    }
}

final class HandCamera: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate {
    private let session = AVCaptureSession()
    private let queue = DispatchQueue(label: "handpilot.camera")
    var onHand: ((CGPoint, Bool, Bool) -> Void)?

    func requestAccess() async -> Bool {
        await withCheckedContinuation { continuation in
            AVCaptureDevice.requestAccess(for: .video) { continuation.resume(returning: $0) }
        }
    }
    func start() {
        queue.async {
            guard self.session.inputs.isEmpty,
                  let camera = AVCaptureDevice.default(for: .video),
                  let input = try? AVCaptureDeviceInput(device: camera),
                  self.session.canAddInput(input) else { return }
            self.session.beginConfiguration()
            self.session.sessionPreset = .low
            self.session.addInput(input)
            let output = AVCaptureVideoDataOutput()
            output.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA]
            output.setSampleBufferDelegate(self, queue: self.queue)
            if self.session.canAddOutput(output) { self.session.addOutput(output) }
            self.session.commitConfiguration()
            self.session.startRunning()
        }
    }
    func stop() { queue.async { if self.session.isRunning { self.session.stopRunning() } } }
    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        guard let buffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        let request = VNDetectHumanHandPoseRequest()
        request.maximumHandCount = 1
        do {
            try VNImageRequestHandler(cvPixelBuffer: buffer, orientation: .up).perform([request])
            guard let hand = request.results?.first,
                  let index = try? hand.recognizedPoint(.indexTip), index.confidence > 0.15 else {
                onHand?(.zero, false, false); return
            }
            let thumb = try? hand.recognizedPoint(.thumbTip)
            let pinch = thumb.map {
                $0.confidence > 0.15 && hypot(index.location.x - $0.location.x, index.location.y - $0.location.y) < 0.10
            } ?? false
            onHand?(CGPoint(x: index.location.x, y: index.location.y), pinch, true)
        } catch { onHand?(.zero, false, false) }
    }
}

final class VoiceCommands {
    private let recognizer = SFSpeechRecognizer(locale: Locale.current)
    private let audio = AVAudioEngine()
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?
    private var lastMatchAt = Date.distantPast
    var onCommand: ((String) -> Void)?

    func start() async {
        let allowed = await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { continuation.resume(returning: $0 == .authorized) }
        }
        guard allowed, let recognizer, recognizer.isAvailable else { return }
        do {
            let request = SFSpeechAudioBufferRecognitionRequest()
            request.shouldReportPartialResults = true
            if recognizer.supportsOnDeviceRecognition { request.requiresOnDeviceRecognition = true }
            self.request = request
            let input = audio.inputNode
            input.installTap(onBus: 0, bufferSize: 1024, format: input.outputFormat(forBus: 0)) { buffer, _ in request.append(buffer) }
            audio.prepare()
            try audio.start()
            task = recognizer.recognitionTask(with: request) { [weak self] result, _ in
                guard let text = result?.bestTranscription.formattedString.lowercased() else { return }
                self?.match(text)
            }
        } catch { stop() }
    }
    func stop() {
        if audio.isRunning { audio.stop(); audio.inputNode.removeTap(onBus: 0) }
        request?.endAudio(); task?.cancel(); request = nil; task = nil
    }
    private func match(_ text: String) {
        let commands = ["double click", "right click", "scroll up", "scroll down", "swipe left", "swipe right", "pause", "resume", "click"]
        guard Date().timeIntervalSince(lastMatchAt) > 1.2,
              let match = commands.first(where: { text.hasSuffix($0) }) else { return }
        lastMatchAt = Date()
        onCommand?(match)
    }
}
