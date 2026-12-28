import AVFoundation
import AudioToolbox
import CoreAudio
import CoreMedia
import Foundation

struct AudioInputDevice: Identifiable, Hashable {
    let uid: String
    let name: String
    var id: String { uid }
}

final class AudioRecorder: NSObject, AVCaptureAudioDataOutputSampleBufferDelegate {
    private var captureSession: AVCaptureSession?
    private var audioOutput: AVCaptureAudioDataOutput?
    private var pendingSamples: [Float] = []
    private let captureQueue = DispatchQueue(label: "untype.audio.capture", qos: .userInteractive)
    private let bufferQueue = DispatchQueue(label: "untype.audio.buffer")

    var onLevel: ((Float) -> Void)?

    static func requestPermission() async -> Bool {
        switch AVCaptureDevice.authorizationStatus(for: .audio) {
        case .authorized:
            return true
        case .notDetermined:
            return await AVCaptureDevice.requestAccess(for: .audio)
        default:
            return false
        }
    }

    static func hasPermission() -> Bool {
        AVCaptureDevice.authorizationStatus(for: .audio) == .authorized
    }

    static func availableInputDevices() -> [AudioInputDevice] {
        let discovery = AVCaptureDevice.DiscoverySession(
            deviceTypes: [.microphone, .external],
            mediaType: .audio,
            position: .unspecified
        )
        return discovery.devices.map { AudioInputDevice(uid: $0.uniqueID, name: $0.localizedName) }
    }

    private static func isBluetoothDevice(_ device: AVCaptureDevice) -> Bool {
        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDevices,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var dataSize: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &dataSize) == noErr else {
            return false
        }
        let count = Int(dataSize) / MemoryLayout<AudioDeviceID>.size
        var deviceIDs = [AudioDeviceID](repeating: 0, count: count)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &dataSize, &deviceIDs) == noErr else {
            return false
        }

        for id in deviceIDs {
            var uidAddr = AudioObjectPropertyAddress(
                mSelector: kAudioDevicePropertyDeviceUID,
                mScope: kAudioObjectPropertyScopeGlobal,
                mElement: kAudioObjectPropertyElementMain
            )
            var uidVal: CFString = "" as CFString
            var uidSize = UInt32(MemoryLayout<CFString>.size)
            let status = withUnsafeMutablePointer(to: &uidVal) { ptr in
                AudioObjectGetPropertyData(id, &uidAddr, 0, nil, &uidSize, ptr)
            }
            if status == noErr && (uidVal as String) == device.uniqueID {
                var tAddr = AudioObjectPropertyAddress(
                    mSelector: kAudioDevicePropertyTransportType,
                    mScope: kAudioObjectPropertyScopeGlobal,
                    mElement: kAudioObjectPropertyElementMain
                )
                var transport: UInt32 = 0
                var tSize = UInt32(MemoryLayout<UInt32>.size)
                if AudioObjectGetPropertyData(id, &tAddr, 0, nil, &tSize, &transport) == noErr {
                    return transport == kAudioDeviceTransportTypeBluetooth ||
                           transport == kAudioDeviceTransportTypeBluetoothLE
                }
            }
        }
        return false
    }

    private static func resolveDevice(forUID deviceUID: String?) -> AVCaptureDevice? {
        if let uid = deviceUID, !uid.isEmpty, uid != "system",
           let exact = AVCaptureDevice(uniqueID: uid) {
            return exact
        }
        if let def = AVCaptureDevice.default(for: .audio), !isBluetoothDevice(def) {
            return def
        }
        let discovery = AVCaptureDevice.DiscoverySession(
            deviceTypes: [.external, .microphone],
            mediaType: .audio,
            position: .unspecified
        )
        if let nonBT = discovery.devices.first(where: { !isBluetoothDevice($0) }) {
            return nonBT
        }
        return AVCaptureDevice.default(for: .audio)
    }

    func startRecording(deviceUID: String? = nil) throws {
        stopAndDiscard()

        guard let device = Self.resolveDevice(forUID: deviceUID) else {
            throw NSError(domain: "UntypeAudio", code: 1, userInfo: [NSLocalizedDescriptionKey: "No microphone available"])
        }

        let session = AVCaptureSession()
        session.beginConfiguration()

        let input = try AVCaptureDeviceInput(device: device)
        guard session.canAddInput(input) else {
            throw NSError(domain: "UntypeAudio", code: 3, userInfo: [NSLocalizedDescriptionKey: "Cannot connect microphone \(device.localizedName)"])
        }
        session.addInput(input)

        let output = AVCaptureAudioDataOutput()
        output.audioSettings = [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVSampleRateKey: 16000.0,
            AVNumberOfChannelsKey: 1,
            AVLinearPCMBitDepthKey: 32,
            AVLinearPCMIsFloatKey: true,
            AVLinearPCMIsBigEndianKey: false,
            AVLinearPCMIsNonInterleaved: false
        ]
        output.setSampleBufferDelegate(self, queue: captureQueue)

        guard session.canAddOutput(output) else {
            throw NSError(domain: "UntypeAudio", code: 4, userInfo: [NSLocalizedDescriptionKey: "Cannot configure audio capture"])
        }
        session.addOutput(output)
        session.commitConfiguration()

        bufferQueue.sync {
            self.pendingSamples.removeAll(keepingCapacity: true)
        }
        self.audioOutput = output
        self.captureSession = session

        session.startRunning()
        NSLog("[Untype] Recording via AVCaptureSession using: %@", device.localizedName)
    }

    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        guard let blockBuffer = CMSampleBufferGetDataBuffer(sampleBuffer) else { return }

        let totalLength = CMBlockBufferGetDataLength(blockBuffer)
        let sampleCount = totalLength / MemoryLayout<Float>.size
        guard sampleCount > 0 else { return }

        var samples = [Float](repeating: 0, count: sampleCount)
        let status = samples.withUnsafeMutableBytes { rawBuf -> OSStatus in
            guard let base = rawBuf.baseAddress else { return -1 }
            return CMBlockBufferCopyDataBytes(blockBuffer, atOffset: 0, dataLength: totalLength, destination: base)
        }
        guard status == kCMBlockBufferNoErr else { return }

        var sum: Float = 0
        for s in samples {
            sum += s * s
        }
        let rms = sqrt(sum / Float(sampleCount))
        DispatchQueue.main.async { [weak self] in
            self?.onLevel?(rms)
        }

        bufferQueue.async { [weak self] in
            self?.pendingSamples.append(contentsOf: samples)
        }
    }

    func popReadyChunkSamples(minWindowSamples: Int = 16000 * 25) -> [Float]? {
        return bufferQueue.sync {
            let total = self.pendingSamples.count
            guard total >= minWindowSamples else { return nil }

            let searchStart = max(16000 * 15, total - 16000 * 6)
            let step = 1600
            var splitIndex = total
            if total - searchStart >= step {
                var bestEnergy = Float.greatestFiniteMagnitude
                var idx = searchStart
                while idx + step <= total {
                    var sum: Float = 0
                    for j in idx..<(idx + step) {
                        let s = self.pendingSamples[j]
                        sum += s * s
                    }
                    if sum < bestEnergy {
                        bestEnergy = sum
                        splitIndex = idx + step / 2
                    }
                    idx += step
                }
            }

            let slice = Array(self.pendingSamples[0..<splitIndex])
            self.pendingSamples.removeFirst(splitIndex)
            return slice
        }
    }

    func stopAndExportTailSamples() -> [Float]? {
        if let output = audioOutput {
            output.setSampleBufferDelegate(nil, queue: nil)
        }
        if let session = captureSession, session.isRunning {
            session.stopRunning()
        }
        self.audioOutput = nil
        self.captureSession = nil

        captureQueue.sync {}
        let tail: [Float] = bufferQueue.sync {
            let copy = self.pendingSamples
            self.pendingSamples.removeAll(keepingCapacity: false)
            return copy
        }

        guard tail.count >= 2400 else { return nil }
        return tail
    }

    func stopAndDiscard() {
        if let output = audioOutput {
            output.setSampleBufferDelegate(nil, queue: nil)
        }
        if let session = captureSession, session.isRunning {
            session.stopRunning()
        }
        self.audioOutput = nil
        self.captureSession = nil

        captureQueue.sync {}
        bufferQueue.sync {
            self.pendingSamples.removeAll(keepingCapacity: false)
        }
    }

    private static func writeWAV(samples: [Float], prefix: String) -> URL? {
        guard let format = AVAudioFormat(
            commonFormat: .pcmFormatFloat32,
            sampleRate: 16000,
            channels: 1,
            interleaved: false
        ) else { return nil }

        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(samples.count)) else {
            return nil
        }
        buffer.frameLength = AVAudioFrameCount(samples.count)
        if let dst = buffer.floatChannelData?[0] {
            samples.withUnsafeBufferPointer { src in
                if let base = src.baseAddress {
                    dst.update(from: base, count: samples.count)
                }
            }
        }

        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("\(prefix)_\(UUID().uuidString).wav")
        do {
            let file = try AVAudioFile(
                forWriting: url,
                settings: format.settings,
                commonFormat: .pcmFormatFloat32,
                interleaved: false
            )
            try file.write(from: buffer)
            return url
        } catch {
            return nil
        }
    }
}
