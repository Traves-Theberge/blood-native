import UIKit
import AVFoundation

protocol ClipDevice: AnyObject {
    var permission: AVAudioApplication.recordPermission { get }
    func ask(_ done: @escaping (Bool) -> Void)
    func start(_ url: URL, recording: Bool, ended: @escaping () -> Void) throws
    func stop()
}

final class SystemClipDevice: NSObject, ClipDevice, AVAudioPlayerDelegate, AVAudioRecorderDelegate {
    private var recorder: AVAudioRecorder?
    private var player: AVAudioPlayer?
    private var ended: (() -> Void)?
    private var restore: (() -> Void)?
    var permission: AVAudioApplication.recordPermission { AVAudioApplication.shared.recordPermission }

    func ask(_ done: @escaping (Bool) -> Void) {
        AVAudioApplication.requestRecordPermission { granted in DispatchQueue.main.async { done(granted) } }
    }

    func start(_ url: URL, recording: Bool, ended: @escaping () -> Void) throws {
        let session = AVAudioSession.sharedInstance()
        let category = session.category
        let mode = session.mode
        let options = session.categoryOptions
        try session.setCategory(recording ? .record : .playback, mode: .default)
        restore = {
            try? session.setActive(false, options: .notifyOthersOnDeactivation)
            try? session.setCategory(category, mode: mode, options: options)
        }
        try session.setActive(true)
        self.ended = ended
        if recording {
            let input = try AVAudioRecorder(url: url, settings: [
                AVFormatIDKey: kAudioFormatMPEG4AAC,
                AVSampleRateKey: 44100,
                AVNumberOfChannelsKey: 1
            ])
            recorder = input
            input.delegate = self
            guard input.record() else { throw CocoaError(.fileWriteUnknown) }
        } else {
            let output = try AVAudioPlayer(contentsOf: url)
            player = output
            output.delegate = self
            guard output.play() else { throw CocoaError(.fileReadUnknown) }
        }
    }

    func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        if player === self.player { ended?() }
    }

    func audioPlayerDecodeErrorDidOccur(_ player: AVAudioPlayer, error: Error?) {
        if player === self.player { ended?() }
    }

    func audioRecorderDidFinishRecording(_ recorder: AVAudioRecorder, successfully flag: Bool) {
        if recorder === self.recorder { ended?() }
    }

    func audioRecorderEncodeErrorDidOccur(_ recorder: AVAudioRecorder, error: Error?) {
        if recorder === self.recorder { ended?() }
    }

    func stop() {
        ended = nil
        recorder?.delegate = nil
        recorder?.stop()
        recorder = nil
        player?.delegate = nil
        player?.stop()
        player = nil
        restore?()
        restore = nil
    }
}

private final class Clip {
    private let device: ClipDevice
    private var draft: URL?
    private var clip: URL?
    private var playing = false
    private var background = false
    private var observers: [NSObjectProtocol] = []

    init(device: ClipDevice) {
        self.device = device
        observers.append(NotificationCenter.default.addObserver(forName: UIApplication.willEnterForegroundNotification, object: nil, queue: .main) { [weak self] _ in
            self?.background = false
        })
        for event in [UIApplication.didEnterBackgroundNotification, AVAudioSession.interruptionNotification, AVAudioSession.mediaServicesWereResetNotification] {
            observers.append(NotificationCenter.default.addObserver(forName: event, object: nil, queue: .main) { [weak self] _ in
                if event == UIApplication.didEnterBackgroundNotification { self?.background = true }
                self?.stop()
            })
        }
    }

    deinit {
        observers.forEach { NotificationCenter.default.removeObserver($0) }
        stop()
        if let clip { try? FileManager.default.removeItem(at: clip) }
    }

    private func stop() {
        if draft != nil || playing { device.stop() }
        if let draft { try? FileManager.default.removeItem(at: draft) }
        draft = nil
        playing = false
    }

    func call(_ method: String, _ args: [Any], _ reply: @escaping Modules.Reply) {
        guard args.isEmpty else { return reply(false, 400, "Expected no arguments") }
        func json(_ value: [String: Bool]) {
            let data = try! JSONEncoder().encode(value)
            reply(true, 200, String(decoding: data, as: UTF8.self))
        }
        if let clip, !FileManager.default.fileExists(atPath: clip.path) { self.clip = nil }
        if background && ["requestPermission", "record", "play"].contains(method) {
            return reply(false, 409, "Audio unavailable in background")
        }
        switch method {
        case "permission", "requestPermission":
            let permission = device.permission
            if method == "requestPermission" && permission == .undetermined {
                return device.ask { granted in json(["granted": granted, "canAskAgain": false]) }
            }
            return json(["granted": permission == .granted, "canAskAgain": permission == .undetermined])
        case "status":
            return json(["recording": draft != nil, "playing": playing, "hasClip": clip != nil])
        case "record", "play":
            guard draft == nil && !playing else { return reply(false, 409, "Audio busy") }
            let url: URL
            if method == "record" {
                guard device.permission == .granted else { return reply(false, 403, "Microphone access required") }
                url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".m4a")
                draft = url
            } else {
                guard let clip else { return reply(false, 404, "No clip") }
                url = clip
                playing = true
            }
            do {
                try device.start(url, recording: draft != nil) { [weak self] in self?.stop() }
            } catch {
                stop()
                return reply(false, 503, "Audio unavailable")
            }
        case "finish":
            guard let draft else { return reply(false, 409, "No recording") }
            device.stop()
            self.draft = nil
            guard let size = try? draft.resourceValues(forKeys: [.fileSizeKey]).fileSize, size > 0 else {
                try? FileManager.default.removeItem(at: draft)
                return reply(false, 503, "No audio recorded")
            }
            if let clip { try? FileManager.default.removeItem(at: clip) }
            clip = draft
        case "clear":
            stop()
            if let clip {
                do { try FileManager.default.removeItem(at: clip) }
                catch { return reply(false, 503, "Could not remove clip") }
                self.clip = nil
            }
        case "stop":
            stop()
        default:
            return reply(false, 404, "Unknown audio method")
        }
        reply(true, 200, "")
    }
}

extension Modules {
    func installAudio(_ device: ClipDevice = SystemClipDevice()) {
        let clip = Clip(device: device)
        for method in ["permission", "requestPermission", "status", "record", "finish", "play", "stop", "clear"] {
            register("audio", method) { args, reply in clip.call(method, args, reply) }
        }
    }
}
