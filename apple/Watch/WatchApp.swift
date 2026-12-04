import SwiftUI
import CoreText
import AVFoundation
import os

@main
struct DidahditWatchApp: App {
    var body: some Scene {
        WindowGroup { WatchCanvas() }
    }
}

private struct WatchCanvas: View {
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var site = CanvasSite()
    @State private var touch: CGPoint?

    var body: some View {
        GeometryReader { geometry in
            Canvas { context, _ in
                context.withCGContext { site.draw($0) }
            }
            .background(.black)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { value in
                    if touch == nil {
                        touch = value.startLocation
                        site.gesture("down", at: value.startLocation)
                    }
                    site.gesture("move", at: value.location)
                }
                .onEnded { value in
                    site.gesture("up", at: value.location)
                    touch = nil
                }
            )
            .onAppear { site.resize(geometry.size) }
            .onChange(of: geometry.size) { _, size in site.resize(size) }
        }
        .ignoresSafeArea()
        .onChange(of: scenePhase) { _, phase in
            if phase != .active {
                if let touch { site.gesture("cancel", at: touch) }
                touch = nil
            }
            site.visibility(phase == .active)
        }
        .overlay {
            if site.failed {
                Text("Didahdit couldn’t load")
                    .multilineTextAlignment(.center)
                    .padding()
            }
        }
        .alert("Watch sound", isPresented: $site.showAudioHelp) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Turn off Silent Mode in Watch Control Center and check the volume and audio output.")
        }
    }
}

// All evaluations and callbacks are serialized on the main thread.
private final class CanvasSite: ObservableObject {
    @Published private var frame: [[Any]] = []
    @Published private(set) var failed = false
    @Published var showAudioHelp = false

    private var script: OpaquePointer?
    private var timers: [Int: DispatchWorkItem] = [:]
    private var measurements: [String: [String: CGFloat]] = [:]
    private var audio = WatchAudio()
    private let speech = AVSpeechSynthesizer()
    private let preferences = UserDefaults.standard
    private let log = Logger(subsystem: "com.tmf.didahdit.watchkitapp", category: "Canvas")

    deinit {
        for item in timers.values { item.cancel() }
        if let script { watchScriptDestroy(script) }
    }

    func resize(_ size: CGSize) {
        let width = Int(size.width)
        let height = Int(size.height)
        guard width > 0, height > 0, !failed else { return }
        if script == nil { load() }
        update("watchResize(\(width), \(height))")
    }

    func gesture(_ phase: String, at point: CGPoint) {
        update("watchGesture('\(phase)', \(point.x), \(point.y))")
    }

    func visibility(_ active: Bool) {
        update("watchVisibility(\(active))")
        if !active { speech.stopSpeaking(at: .immediate) }
    }

    private func load() {
        script = watchScriptCreate(Unmanaged.passUnretained(self).toOpaque()) { owner, message in
            guard let owner, let message else { return nil }
            return Unmanaged<CanvasSite>.fromOpaque(owner).takeUnretainedValue().receive(String(cString: message))
        }
        guard script != nil, let root = Bundle.main.resourceURL?.appendingPathComponent("CanvasSite") else {
            failed = true
            return
        }
        for name in ["CanvasHost.js", "timing.js", "keyer.js", "debouncer.js", "coder.js", "WatchSounder.js",
                     "library.js", "main.js", "WatchSettings.js"] {
            do {
                let source = try String(contentsOf: root.appendingPathComponent(name), encoding: .utf8)
                if !evaluate(source, named: name) {
                    failed = true
                    return
                }
            } catch {
                failed = true
                log.error("Missing canvas script: \(name, privacy: .public)")
                return
            }
        }
    }

    @discardableResult
    private func evaluate(_ code: String, named name: String) -> Bool {
        guard let script else { return false }
        if let error = watchScriptEvaluate(script, code, name) {
            log.error("\(name, privacy: .public): \(String(cString: error), privacy: .public)")
            free(error)
            return false
        }
        return true
    }

    private func update(_ code: String) {
        guard script != nil, !failed else { return }
        if !evaluate(code + "; watchHost(watchFrame());", named: "watchOS") {
            failed = true
        }
    }

    private func receive(_ message: String) -> UnsafeMutablePointer<CChar>? {
        guard let parts = try? JSONSerialization.jsonObject(with: Data(message.utf8)) as? [Any] else { return nil }
        if let commands = parts as? [[Any]] {
            frame = commands
            return nil
        }
        guard let action = parts.first as? String else { return nil }

        func text(_ index: Int) -> String { parts[index] as? String ?? "" }
        func number(_ index: Int) -> Double { parts[index] as? Double ?? 0 }
        func response(_ value: Any) -> UnsafeMutablePointer<CChar>? {
            guard let bytes = try? JSONSerialization.data(withJSONObject: value, options: .fragmentsAllowed) else { return nil }
            return strdup(String(decoding: bytes, as: UTF8.self))
        }

        switch action {
        case "get":
            return response(preferences.string(forKey: "canvas." + text(1)) as Any? ?? NSNull())
        case "set":
            preferences.set(text(2), forKey: "canvas." + text(1))
        case "remove":
            preferences.removeObject(forKey: "canvas." + text(1))
        case "schedule":
            let id = Int(number(1))
            let item = DispatchWorkItem { [weak self] in
                self?.timers.removeValue(forKey: id)
                self?.update("watchTimer(\(id))")
            }
            timers[id]?.cancel()
            timers[id] = item
            DispatchQueue.main.asyncAfter(deadline: .now() + number(2) / 1000, execute: item)
        case "cancel":
            timers.removeValue(forKey: Int(number(1)))?.cancel()
        case "measure":
            return response(measure(font: text(1), text: text(2)))
        case "time":
            return response(ProcessInfo.processInfo.systemUptime)
        case "tone":
            if let error = audio.play(frequency: number(1), duration: number(2), at: number(3)) {
                audioFailed(error)
            }
        case "chime":
            if let error = audio.chime(frequency: number(1), at: number(2)) { audioFailed(error) }
        case "key":
            if let error = audio.key(parts[1] as? Bool ?? false, frequency: number(2)) { audioFailed(error) }
        case "stopAudio":
            audio.stop()
        case "speaking":
            return response(speech.isSpeaking)
        case "speak":
            let utterance = AVSpeechUtterance(string: text(1))
            utterance.volume = 0.5
            speech.speak(utterance)
        case "soundHelp":
            showAudioHelp = true
        default:
            break
        }
        return nil
    }

    private func audioFailed(_ error: Error) {
        log.error("Watch audio: \(error.localizedDescription, privacy: .public)")
        guard !showAudioHelp else { return }
        showAudioHelp = true
        // Finish the current JavaScript call before resetting its playback state.
        DispatchQueue.main.async { [weak self] in self?.update("watchStopPlayback()") }
    }

    private func measure(font: String, text: String) -> [String: CGFloat] {
        let key = font + "\u{0}" + text
        if let cached = measurements[key] { return cached }
        let face = Self.typeface(font)
        let line = Self.line(text, font: face)
        let bounds = CTLineGetBoundsWithOptions(line, .useGlyphPathBounds)
        let metrics = [
            "actualBoundingBoxLeft": bounds.isEmpty ? 0 : -bounds.minX,
            "actualBoundingBoxRight": bounds.isEmpty ? 0 : bounds.maxX,
            "actualBoundingBoxAscent": bounds.isEmpty ? 0 : bounds.maxY,
            "actualBoundingBoxDescent": bounds.isEmpty ? 0 : -bounds.minY,
            "fontBoundingBoxAscent": CTFontGetAscent(face),
            "fontBoundingBoxDescent": CTFontGetDescent(face)
        ]
        if measurements.count >= 800 { measurements.removeAll(keepingCapacity: true) }
        measurements[key] = metrics
        return metrics
    }

    func draw(_ context: CGContext) {
        for command in frame {
            guard let operation = command.first as? String, let color = command[1] as? String else { continue }
            switch operation {
            case "clip":
                guard let commands = command[2] as? [[Any]] else { continue }
                context.saveGState()
                context.addPath(Self.makePath(commands))
                context.clip()
            case "restore":
                context.restoreGState()
            case "rect":
                context.setFillColor(Self.color(color))
                context.fill(CGRect(x: Self.number(command, 2), y: Self.number(command, 3),
                                    width: Self.number(command, 4), height: Self.number(command, 5)))
            case "text":
                guard let weight = command[2] as? String, let text = command[3] as? String else { continue }
                context.saveGState()
                context.translateBy(x: Self.number(command, 4), y: Self.number(command, 5))
                context.scaleBy(x: command.count > 6 ? Self.number(command, 6) : 1, y: -1)
                context.textMatrix = .identity
                context.textPosition = .zero
                CTLineDraw(Self.line(text, font: Self.typeface(weight), color: Self.color(color)), context)
                context.restoreGState()
            case "fill", "stroke":
                guard let commands = command[2] as? [[Any]] else { continue }
                context.addPath(Self.makePath(commands))
                if operation == "fill" {
                    context.setFillColor(Self.color(color))
                    context.fillPath()
                } else {
                    context.setStrokeColor(Self.color(color))
                    context.setLineWidth(Self.number(command, 3))
                    context.strokePath()
                }
            default:
                break
            }
        }
    }

    private static func makePath(_ commands: [[Any]]) -> CGPath {
        let path = CGMutablePath()
        for command in commands {
            guard let operation = command.first as? String else { continue }
            func point(_ index: Int) -> CGPoint {
                CGPoint(x: number(command, index), y: number(command, index + 1))
            }
            switch operation {
            case "move": path.move(to: point(1))
            case "line": path.addLine(to: point(1))
            case "arcTo": path.addArc(tangent1End: point(1), tangent2End: point(3), radius: max(0, number(command, 5)))
            case "arc":
                let center = point(1)
                let radius = max(0, number(command, 3))
                let start = number(command, 4)
                let end = number(command, 5)
                if abs(end - start) >= 2 * .pi {
                    path.addEllipse(in: CGRect(x: center.x - radius, y: center.y - radius,
                                               width: 2 * radius, height: 2 * radius))
                } else {
                    path.addArc(center: center, radius: radius, startAngle: start,
                                endAngle: end, clockwise: command[6] as? Bool ?? false)
                }
            case "close": path.closeSubpath()
            default: break
            }
        }
        return path
    }

    private static func number(_ command: [Any], _ index: Int) -> CGFloat {
        (command[index] as? NSNumber).map { CGFloat($0.doubleValue) } ?? 0
    }

    private static func color(_ source: String) -> CGColor {
        var hex = String(source.dropFirst())
        if hex.count == 3 || hex.count == 4 { hex = hex.map { "\($0)\($0)" }.joined() }
        if hex.count == 6 { hex += "ff" }
        let value = UInt32(hex, radix: 16) ?? 0x000000ff
        func channel(_ shift: Int) -> CGFloat { CGFloat((value >> shift) & 255) / 255 }
        return CGColor(red: channel(24), green: channel(16), blue: channel(8), alpha: channel(0))
    }

    private static func typeface(_ spec: String) -> CTFont {
        let fields = spec.split(separator: " ")
        let size = fields.dropFirst().first.flatMap { Double($0.dropLast(2)) } ?? 10
        let name = fields.first == "bold" ? "Helvetica-Bold" : "Helvetica"
        return CTFontCreateWithName(name as CFString, max(1, min(size, 2000)), nil)
    }

    private static func line(_ text: String, font: CTFont, color: CGColor? = nil) -> CTLine {
        var attributes: [NSAttributedString.Key: Any] = [NSAttributedString.Key(kCTFontAttributeName as String): font]
        if let color { attributes[NSAttributedString.Key(kCTForegroundColorAttributeName as String)] = color }
        return CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: attributes))
    }
}

private final class WatchAudio {
    private enum OutputError: Error { case noAudibleOutput }

    private final class KeySignal {
        let pointer: OpaquePointer

        init?(sampleRate: Double) {
            guard let pointer = toneSignalCreate(sampleRate) else { return nil }
            self.pointer = pointer
        }

        deinit { toneSignalDestroy(pointer) }
    }

    private let engine = AVAudioEngine()
    private let playback = AVAudioPlayerNode()
    private let rate = 22_050.0

    private lazy var format = AVAudioFormat(standardFormatWithSampleRate: rate, channels: 1)
    private lazy var keySignal = KeySignal(sampleRate: rate)

    private func start() throws {
        if playback.engine == nil {
            guard let format, let keySignal else { throw OutputError.noAudibleOutput }
            let keySource = AVAudioSourceNode(format: format) { _, _, frameCount, buffers in
                let output = UnsafeMutableAudioBufferListPointer(buffers)
                guard let data = output[0].mData else { return kAudio_ParamError }
                toneSignalRender(keySignal.pointer, data.assumingMemoryBound(to: Float.self), Int(frameCount))
                return noErr
            }
            engine.attach(playback)
            engine.attach(keySource)
            engine.connect(playback, to: engine.mainMixerNode, format: format)
            engine.connect(keySource, to: engine.mainMixerNode, format: format)
        }
        if !engine.isRunning { try engine.start() }
        #if !targetEnvironment(simulator)
        let session = AVAudioSession.sharedInstance()
        guard session.outputVolume > 0, !session.currentRoute.outputs.isEmpty else {
            throw OutputError.noAudibleOutput
        }
        #endif
    }

    func play(frequency: Double, duration: Double, at time: Double) -> Error? {
        do {
            try start()
            guard let tone = buffer(frequency: frequency, duration: duration) else { return nil }
            schedule(tone, at: time)
            return nil
        } catch {
            return error
        }
    }

    func chime(frequency: Double, at time: TimeInterval) -> Error? {
        do {
            try start()
            guard let chime = makeBuffer(duration: 0.38, sample: { t, _ in
                let attack = min(1, t / 0.008)
                let decay = exp(-12 * t) * min(1, (0.38 - t) / 0.04)
                let bell = sin(2 * .pi * frequency * t) + 0.22 * sin(3 * .pi * frequency * t)
                return 0.115 * attack * decay * bell
            }) else { return nil }
            schedule(chime, at: time)
            return nil
        } catch {
            return error
        }
    }

    private func schedule(_ buffer: AVAudioPCMBuffer, at time: TimeInterval) {
        let delay = max(0, time - ProcessInfo.processInfo.systemUptime) + 0.025
        let host = mach_absolute_time() + AVAudioTime.hostTime(forSeconds: delay)
        playback.scheduleBuffer(buffer, at: AVAudioTime(hostTime: host))
        if !playback.isPlaying { playback.play() }
    }

    func key(_ down: Bool, frequency: Double) -> Error? {
        if !down {
            if let keySignal { toneSignalSetFrequency(keySignal.pointer, 0) }
            return nil
        }
        guard (1...2_000).contains(frequency), let keySignal else { return nil }
        do {
            try start()
            toneSignalSetFrequency(keySignal.pointer, UInt32(frequency.rounded()))
            return nil
        } catch {
            return error
        }
    }

    func stop() {
        playback.stop()
        if let keySignal { toneSignalReset(keySignal.pointer) }
        engine.stop()
    }

    private func buffer(frequency: Double, duration: Double) -> AVAudioPCMBuffer? {
        guard frequency > 0 else { return nil }
        let ramp = min(0.012, duration / 3)
        return makeBuffer(duration: duration) { time, remaining in
            let position = min(1, min(time, remaining) / ramp)
            let envelope = (1 - cos(.pi * position)) / 2
            return sin(2 * .pi * frequency * time) * envelope * 0.30
        }
    }

    private func makeBuffer(duration: Double, sample: (Double, Double) -> Double) -> AVAudioPCMBuffer? {
        guard duration > 0, duration <= 2, let format else { return nil }
        let count = Int(duration * rate)
        guard count > 0, let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(count)),
              let samples = buffer.floatChannelData?[0] else { return nil }
        buffer.frameLength = AVAudioFrameCount(count)
        for offset in 0..<count {
            samples[offset] = Float(sample(Double(offset) / rate, Double(count - 1 - offset) / rate))
        }
        return buffer
    }
}
