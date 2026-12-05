import AVFoundation
import AppKit
import CoreAudio

/// The microphone while talking. Gives back 16 kHz mono, which is what Whisper wants.
final class Recorder {
  private var engine: AVAudioEngine?
  private var samples: [Float] = []
  private let lock = NSLock()
  private(set) var level: Float = 0
  private let target = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: 16000, channels: 1, interleaved: false)!

  func start(device uid: String) throws {
    lock.lock(); samples = []; level = 0; lock.unlock()
    let engine = AVAudioEngine()
    self.engine = engine
    let input = engine.inputNode
    if !uid.isEmpty, var id = Devices.id(of: uid), let unit = input.audioUnit {
      AudioUnitSetProperty(unit, kAudioOutputUnitProperty_CurrentDevice, kAudioUnitScope_Global, 0, &id, UInt32(MemoryLayout<AudioDeviceID>.size))
    }
    let format = input.outputFormat(forBus: 0)
    guard format.sampleRate > 0, let converter = AVAudioConverter(from: format, to: target) else { throw Problem("找不到麦克风") }
    input.installTap(onBus: 0, bufferSize: 2048, format: format) { [weak self] buffer, _ in
      guard let self else { return }
      let cap = AVAudioFrameCount(Double(buffer.frameLength) * 16000 / format.sampleRate) + 32
      guard let out = AVAudioPCMBuffer(pcmFormat: self.target, frameCapacity: cap) else { return }
      var fed = false
      converter.convert(to: out, error: nil) { _, status in
        if fed { status.pointee = .noDataNow; return nil }
        fed = true
        status.pointee = .haveData
        return buffer
      }
      guard let ch = out.floatChannelData?[0] else { return }
      let chunk = Array(UnsafeBufferPointer(start: ch, count: Int(out.frameLength)))
      var sum: Float = 0
      for x in chunk { sum += x * x }
      self.lock.lock()
      self.samples += chunk
      self.level = chunk.isEmpty ? 0 : (sum / Float(chunk.count)).squareRoot()
      self.lock.unlock()
    }
    engine.prepare()
    try engine.start()
  }

  /// Stops and writes a 16-bit WAV. Returns its length in seconds.
  @discardableResult
  func stop(to url: URL?) -> Double {
    engine?.inputNode.removeTap(onBus: 0)
    engine?.stop()
    engine = nil
    lock.lock(); let s = samples; samples = []; lock.unlock()
    if let url { Wav.write(s, to: url) }
    return Double(s.count) / 16000
  }
}

enum Wav {
  static func write(_ s: [Float], to url: URL) {
    var pcm = Data(capacity: s.count * 2)
    for x in s {
      var v = Int16(max(-1, min(1, x)) * 32767).littleEndian
      withUnsafeBytes(of: &v) { pcm.append(contentsOf: $0) }
    }
    var d = Data()
    func put<T>(_ v: T) { var v = v; withUnsafeBytes(of: &v) { d.append(contentsOf: $0) } }
    d.append(Data("RIFF".utf8)); put(UInt32(36 + pcm.count).littleEndian)
    d.append(Data("WAVEfmt ".utf8)); put(UInt32(16).littleEndian); put(UInt16(1).littleEndian); put(UInt16(1).littleEndian)
    put(UInt32(16000).littleEndian); put(UInt32(32000).littleEndian); put(UInt16(2).littleEndian); put(UInt16(16).littleEndian)
    d.append(Data("data".utf8)); put(UInt32(pcm.count).littleEndian); d.append(pcm)
    try? d.write(to: url)
  }
}

/// Microphones, and muting whatever else is playing while you talk.
enum Devices {
  struct Mic: Hashable { let uid: String, name: String }

  private static func prop<T>(_ obj: AudioObjectID, _ sel: AudioObjectPropertySelector, _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal, _ value: inout T) -> Bool {
    var a = AudioObjectPropertyAddress(mSelector: sel, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    var size = UInt32(MemoryLayout<T>.size)
    return AudioObjectGetPropertyData(obj, &a, 0, nil, &size, &value) == noErr
  }

  private static func all() -> [AudioDeviceID] {
    var a = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDevices, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
    var size: UInt32 = 0
    AudioObjectGetPropertyDataSize(AudioObjectID(kAudioObjectSystemObject), &a, 0, nil, &size)
    var ids = [AudioDeviceID](repeating: 0, count: Int(size) / MemoryLayout<AudioDeviceID>.size)
    AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &a, 0, nil, &size, &ids)
    return ids
  }

  private static func string(_ id: AudioDeviceID, _ sel: AudioObjectPropertySelector) -> String {
    var s: Unmanaged<CFString>?
    var a = AudioObjectPropertyAddress(mSelector: sel, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
    var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
    guard AudioObjectGetPropertyData(id, &a, 0, nil, &size, &s) == noErr, let s else { return "" }
    return s.takeRetainedValue() as String
  }

  static func microphones() -> [Mic] {
    all().compactMap { id in
      var a = AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyStreams, mScope: kAudioDevicePropertyScopeInput, mElement: kAudioObjectPropertyElementMain)
      var size: UInt32 = 0
      AudioObjectGetPropertyDataSize(id, &a, 0, nil, &size)
      return size > 0 ? Mic(uid: string(id, kAudioDevicePropertyDeviceUID), name: string(id, kAudioObjectPropertyName)) : nil
    }
  }

  static func id(of uid: String) -> AudioDeviceID? { all().first { string($0, kAudioDevicePropertyDeviceUID) == uid } }

  static func defaultInputName() -> String {
    var id = AudioDeviceID(0)
    return prop(AudioObjectID(kAudioObjectSystemObject), kAudioHardwarePropertyDefaultInputDevice, kAudioObjectPropertyScopeGlobal, &id) ? string(id, kAudioObjectPropertyName) : ""
  }

  private static var mutedByUs: AudioDeviceID?

  static func muteOutput(_ on: Bool) {
    if on {
      var out = AudioDeviceID(0)
      guard prop(AudioObjectID(kAudioObjectSystemObject), kAudioHardwarePropertyDefaultOutputDevice, kAudioObjectPropertyScopeGlobal, &out) else { return }
      var muted: UInt32 = 0
      guard prop(out, kAudioDevicePropertyMute, kAudioDevicePropertyScopeOutput, &muted), muted == 0 else { return }
      var one: UInt32 = 1
      var a = AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyMute, mScope: kAudioDevicePropertyScopeOutput, mElement: kAudioObjectPropertyElementMain)
      if AudioObjectSetPropertyData(out, &a, 0, nil, UInt32(MemoryLayout<UInt32>.size), &one) == noErr { mutedByUs = out }
    } else if let out = mutedByUs {
      var zero: UInt32 = 0
      var a = AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyMute, mScope: kAudioDevicePropertyScopeOutput, mElement: kAudioObjectPropertyElementMain)
      AudioObjectSetPropertyData(out, &a, 0, nil, UInt32(MemoryLayout<UInt32>.size), &zero)
      mutedByUs = nil
    }
  }
}

enum Sound {
  static func play(_ name: String) { NSSound(named: NSSound.Name(name))?.play() }
}
