import Flutter
import AVFoundation
import Speech
import MediaPlayer
import UIKit
import NaturalLanguage

/// Direct OS speech only. No recording URLs, persistent audio buffers or HTTP.
final class LocalSpeech: NSObject, FlutterStreamHandler, AVSpeechSynthesizerDelegate, AVAudioPlayerDelegate {
  private let methods: FlutterMethodChannel
  private let events: FlutterEventChannel
  private var sink: FlutterEventSink?
  private let synth = AVSpeechSynthesizer()
  private var session: String?
  private var chunks: [String] = []
  private var fileMode = false
  private var fileCount = 0
  private var audioFiles: [Int: String] = [:]
  private var filePlayer: AVAudioPlayer?
  private var preparedPlayer: AVAudioPlayer?
  private var preparedIndex: Int?
  private var fileTimeout: Timer?
  private var preparationTask: UIBackgroundTaskIdentifier = .invalid
  private var index = 0
  private var voice: AVSpeechSynthesisVoice?
  private var rate: Float = 1
  private var current: AVSpeechUtterance?
  private var paused = false
  private var sleepTimer: Timer?
  private var microphone: AVAudioEngine?
  private var tapInstalled = false
  private var request: SFSpeechAudioBufferRecognitionRequest?
  private var recognition: SFSpeechRecognitionTask?
  private var dictation: String?
  private var observers: [NSObjectProtocol] = []
  private var commands: [(MPRemoteCommand, Any)] = []

  init(messenger: FlutterBinaryMessenger) {
    methods = FlutterMethodChannel(name: "reading_workspace/local_speech", binaryMessenger: messenger)
    events = FlutterEventChannel(name: "reading_workspace/local_speech_events", binaryMessenger: messenger)
    super.init()
    synth.delegate = self
    methods.setMethodCallHandler { [weak self] call, result in self?.handle(call, result) }
    events.setStreamHandler(self)
    let center = NotificationCenter.default
    observers.append(center.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] notification in
      if (notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt) == AVAudioSession.InterruptionType.began.rawValue {
        self?.pause(); self?.cancelDictation(notify: true)
      }
    })
    observers.append(center.addObserver(forName: AVAudioSession.routeChangeNotification, object: nil, queue: .main) { [weak self] notification in
      if (notification.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt) == AVAudioSession.RouteChangeReason.oldDeviceUnavailable.rawValue {
        self?.pause(); self?.cancelDictation(notify: true)
      }
    })
    observers.append(center.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main) { [weak self] _ in self?.cancelDictation(notify: true) })
    observers.append(center.addObserver(forName: UIApplication.willTerminateNotification, object: nil, queue: .main) { [weak self] _ in self?.stop(); self?.cancelDictation() })
    let remote = MPRemoteCommandCenter.shared()
    func bind(_ command: MPRemoteCommand, _ action: @escaping () -> Void) {
      let token = command.addTarget { _ in DispatchQueue.main.async { action() }; return .success }
      commands.append((command, token))
    }
    bind(remote.playCommand) { [weak self] in self?.resume() }
    bind(remote.pauseCommand) { [weak self] in self?.pause() }
    bind(remote.stopCommand) { [weak self] in self?.stop() }
    bind(remote.nextTrackCommand) { [weak self] in self?.skip(1) }
    bind(remote.previousTrackCommand) { [weak self] in self?.skip(-1) }
  }
  deinit {
    observers.forEach { NotificationCenter.default.removeObserver($0) }
    commands.forEach { $0.0.removeTarget($0.1) }
  }
  func onListen(withArguments arguments: Any?, eventSink events: @escaping FlutterEventSink) -> FlutterError? { sink = events; return nil }
  func onCancel(withArguments arguments: Any?) -> FlutterError? { sink = nil; return nil }
  private func emit(_ type: String, _ extra: [String: Any] = [:]) {
    guard let session = session else { return }
    sink?(["type": type, "session": session, "index": index].merging(extra) { _, new in new })
    if type == "playing" || type == "paused" {
      MPNowPlayingInfoCenter.default().nowPlayingInfo = [MPMediaItemPropertyTitle: "Quolivra", MPNowPlayingInfoPropertyPlaybackRate: type == "playing" ? rate : 0]
      MPNowPlayingInfoCenter.default().playbackState = type == "playing" ? .playing : .paused
    }
  }
  private func handle(_ call: FlutterMethodCall, _ result: @escaping FlutterResult) {
    let args = call.arguments as? [String: Any] ?? [:]
    switch call.method {
    case "voices":
      let locale = args["locale"] as? String
      let requestedLanguage = locale.flatMap { Locale(identifier: $0).languageCode }
      result(AVSpeechSynthesisVoice.speechVoices().filter { locale == nil || (requestedLanguage != nil && Locale(identifier: $0.language).languageCode == requestedLanguage) }
        .sorted { left, right in
          let leftExact = left.language.caseInsensitiveCompare(locale ?? "") == .orderedSame
          let rightExact = right.language.caseInsensitiveCompare(locale ?? "") == .orderedSame
          if leftExact != rightExact { return leftExact }
          return left.name < right.name
        }.map { ["id": $0.identifier, "name": $0.name, "locale": $0.language, "languageName": Locale.current.localizedString(forIdentifier: $0.language) ?? $0.language] })
    case "detectLanguage":
      let detector = NLLanguageRecognizer()
      detector.processString(String((args["text"] as? String ?? "").prefix(4000)))
      let hypotheses = detector.languageHypotheses(withMaximum: 1)
      if let first = hypotheses.first, first.value >= 0.5 { result(first.key.rawValue) }
      else { result(nil) }
    case "dictationLanguages":
      // The iOS 15 Speech API has no installed-asset inventory. Do not label
      // merely supported languages as downloaded. TTS inventory is independent.
      result([String]())
    case "listen":
      cancelDictation(); stop()
      guard let items = args["chunks"] as? [String], !items.isEmpty,
            let identifier = args["voice"] as? String, let selected = AVSpeechSynthesisVoice(identifier: identifier),
            let locale = args["locale"] as? String, selected.language.caseInsensitiveCompare(locale) == .orderedSame,
            let token = args["session"] as? String else { result(failure()); return }
      chunks = items; voice = selected; index = max(0, min(items.count - 1, args["index"] as? Int ?? 0))
      rate = max(0.75, min(2, (args["rate"] as? NSNumber)?.floatValue ?? 1)); session = token; paused = false
      do {
        try activatePlayback(); speak()
        let minutes = max(0, min(60, args["sleepMinutes"] as? Int ?? 0))
        if minutes > 0 { sleepTimer = Timer.scheduledTimer(withTimeInterval: Double(minutes * 60), repeats: false) { [weak self] _ in self?.stop() } }
        result(nil)
      } catch { stop(); result(failure()) }
    case "listenFiles":
      cancelDictation(); stop()
      guard let count = args["count"] as? Int, count > 0,
            let token = args["session"] as? String,
            let identifier = args["voice"] as? String,
            (identifier.hasPrefix("local-piper:") || identifier.hasPrefix("local-supertonic:")) else { result(failure()); return }
      fileMode = true; fileCount = count; session = token
      index = max(0, min(count - 1, args["index"] as? Int ?? 0))
      rate = max(0.75, min(2, (args["rate"] as? NSNumber)?.floatValue ?? 1)); paused = false
      do {
        try activatePlayback(); speak()
        let minutes = max(0, min(60, args["sleepMinutes"] as? Int ?? 0))
        if minutes > 0 { sleepTimer = Timer.scheduledTimer(withTimeInterval: Double(minutes * 60), repeats: false) { [weak self] _ in self?.stop() } }
        result(nil)
      } catch { stop(); result(failure()) }
    case "audioFile":
      if fileMode, args["session"] as? String == session,
         let position = args["index"] as? Int, position >= index, position <= min(index + 6, fileCount - 1),
         let path = args["path"] as? String, validAudioPath(path) {
        audioFiles[position] = path
        if position == index && filePlayer == nil && !paused { speak() }
        else { prepareNextFile() }
      }
      result(nil)
    case "pause":
      if args["session"] == nil || args["session"] as? String == session { pause() }; result(nil)
    case "resume":
      if args["session"] == nil || args["session"] as? String == session { resume() }; result(nil)
    case "stop":
      if args["session"] as? String == session { stop() }
      result(nil)
    case "stopAll": stop(); cancelDictation(notify: true); result(nil)
    case "speechSettings":
      stop(); cancelDictation(notify: true)
      if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
      result(nil)
    case "dictationAvailable":
      if args["locale"] as? String == "auto" { result(FlutterError(code: "auto_dictation_unavailable", message: "Choose a dictation language", details: nil)); return }
      let recognizer = SFSpeechRecognizer(locale: Locale(identifier: args["locale"] as? String ?? "en-US"))
      result(recognizer?.supportsOnDeviceRecognition == true)
    case "dictate":
      pause(); cancelDictation()
      guard let token = args["session"] as? String, let locale = args["locale"] as? String else { result(failure()); return }
      guard locale != "auto" else { result(FlutterError(code: "auto_dictation_unavailable", message: "Choose a dictation language", details: nil)); return }
      dictation = token
      SFSpeechRecognizer.requestAuthorization { [weak self] status in
        DispatchQueue.main.async {
          guard let self = self, self.dictation == token else { result(self?.failure() ?? FlutterError(code: "cancelled", message: "Cancelled", details: nil)); return }
          guard status == .authorized else { self.cancelDictation(); result(self.failure()); return }
          AVAudioSession.sharedInstance().requestRecordPermission { [weak self] allowed in
            DispatchQueue.main.async {
              guard let self = self, self.dictation == token else { result(FlutterError(code: "cancelled", message: "Cancelled", details: nil)); return }
              guard allowed else { self.cancelDictation(); result(self.failure()); return }
              do { try self.startDictation(token, locale); result(["awaitsReady": true]) }
              catch { self.cancelDictation(); result(self.failure()) }
            }
          }
        }
      }
    case "finishDictation":
      if args["session"] as? String == dictation { microphone?.stop(); if tapInstalled { microphone?.inputNode.removeTap(onBus: 0); tapInstalled = false }; microphone = nil; request?.endAudio() }
      result(nil)
    case "cancelDictation":
      if args["session"] as? String == dictation { cancelDictation() }
      result(nil)
    default: result(FlutterMethodNotImplemented)
    }
  }
  private func failure() -> FlutterError { FlutterError(code: "unavailable", message: "On-device speech unavailable or permission denied", details: nil) }
  private func activatePlayback() throws {
    let audio = AVAudioSession.sharedInstance()
    try audio.setCategory(.playback, mode: .spokenAudio, options: [])
    try audio.setActive(true)
  }
  private func speak() {
    if fileMode { playFile(); return }
    guard session != nil, !paused, index < chunks.count else { return }
    let utterance = AVSpeechUtterance(string: chunks[index])
    utterance.voice = voice
    utterance.rate = max(AVSpeechUtteranceMinimumSpeechRate, min(AVSpeechUtteranceMaximumSpeechRate, AVSpeechUtteranceDefaultSpeechRate * rate))
    current = utterance; synth.speak(utterance)
  }
  private func pause() {
    guard session != nil, !paused else { return }
    paused = true; current = nil; clearFilePlayer(); synth.stopSpeaking(at: .immediate); emit("paused")
    try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
  }
  private func resume() {
    guard session != nil, paused else { return }
    do { try activatePlayback(); paused = false; speak() }
    catch { emit("error"); stop() }
  }
  private func skip(_ delta: Int) {
    guard session != nil else { return }
    current = nil; clearFilePlayer(); synth.stopSpeaking(at: .immediate)
    index = max(0, min((fileMode ? fileCount : chunks.count) - 1, index + delta))
    if paused { emit("paused") } else { speak() }
  }
  private func stop(notify: Bool = true) {
    if notify { emit("stopped") }; session = nil; current = nil; chunks = []; paused = false
    clearFilePlayer(); fileMode = false; fileCount = 0; audioFiles = [:]
    sleepTimer?.invalidate(); sleepTimer = nil; synth.stopSpeaking(at: .immediate)
    MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
    MPNowPlayingInfoCenter.default().playbackState = .stopped
    if microphone == nil { try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation) }
  }
  func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didStart utterance: AVSpeechUtterance) {
    if utterance === current { emit("playing") }
  }
  func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
    guard utterance === current, session != nil, !paused else { return }
    current = nil
    if index + 1 < chunks.count { index += 1; speak() }
    else { emit("completed"); session = nil; chunks = []; sleepTimer?.invalidate(); sleepTimer = nil; MPNowPlayingInfoCenter.default().nowPlayingInfo = nil; try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation) }
  }
  private func validAudioPath(_ path: String) -> Bool {
    let url = URL(fileURLWithPath: path).resolvingSymlinksInPath().standardizedFileURL
    let root = URL(fileURLWithPath: NSTemporaryDirectory()).resolvingSymlinksInPath().standardizedFileURL.path
    guard url.path.hasPrefix(root + "/reading-voice-"), url.pathExtension == "wav",
          let attributes = try? FileManager.default.attributesOfItem(atPath: url.path),
          let size = attributes[.size] as? NSNumber else { return false }
    return size.intValue > 44 && size.intValue <= 8_000_000
  }
  private func clearFilePlayer() {
    preparedPlayer?.stop(); preparedPlayer = nil; preparedIndex = nil
    fileTimeout?.invalidate(); fileTimeout = nil
    filePlayer?.delegate = nil; filePlayer?.stop(); filePlayer = nil
    if preparationTask != .invalid {
      UIApplication.shared.endBackgroundTask(preparationTask); preparationTask = .invalid
    }
  }
  private func playFile() {
    guard session != nil, !paused, index < fileCount else { return }
    let ready = preparedIndex == index ? preparedPlayer : nil
    preparedPlayer = nil; preparedIndex = nil
    clearFilePlayer()
    audioFiles = audioFiles.filter { $0.key >= index && $0.key <= index + 6 }
    guard let path = audioFiles[index], validAudioPath(path) else {
      preparationTask = UIApplication.shared.beginBackgroundTask(withName: "Local voice preparation") { [weak self] in
        DispatchQueue.main.async {
          self?.emit("error", ["reason": "playback_synthesis"]); self?.stop(notify: false)
        }
      }
      audioFiles.removeValue(forKey: index); emit("audioRequest")
      fileTimeout = Timer.scheduledTimer(withTimeInterval: 120, repeats: false) { [weak self] _ in
        guard let self = self, self.session != nil, !self.paused, self.filePlayer == nil else { return }
        self.emit("error", ["reason": "playback_synthesis"]); self.stop(notify: false)
      }
      return
    }
    do {
      let player = try ready ?? AVAudioPlayer(contentsOf: URL(fileURLWithPath: path))
      filePlayer = player; player.delegate = self
      guard player.play() else { throw NSError(domain: "LocalSpeech", code: 3) }
      emit("playing")
      prepareNextFile()
    } catch { emit("error", ["reason": "playback_output"]); stop(notify: false) }
  }
  private func prepareNextFile() {
    guard filePlayer != nil, preparedPlayer == nil, index + 1 < fileCount,
          let path = audioFiles[index + 1], validAudioPath(path) else { return }
    if let next = try? AVAudioPlayer(contentsOf: URL(fileURLWithPath: path)), next.prepareToPlay() {
      preparedPlayer = next; preparedIndex = index + 1
    }
  }
  func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
    guard player === filePlayer, session != nil, !paused else { return }
    filePlayer?.delegate = nil; filePlayer = nil
    if !flag { emit("error", ["reason": "playback_output"]); stop(notify: false); return }
    if index + 1 < fileCount { index += 1; speak() }
    else { emit("completed"); stop(notify: false) }
  }
  func audioPlayerDecodeErrorDidOccur(_ player: AVAudioPlayer, error: Error?) {
    guard player === filePlayer else { return }
    emit("error", ["reason": "playback_output"]); stop(notify: false)
  }
  private func startDictation(_ token: String, _ locale: String) throws {
    guard let recognizer = SFSpeechRecognizer(locale: Locale(identifier: locale)), recognizer.isAvailable, recognizer.supportsOnDeviceRecognition else { throw NSError(domain: "LocalSpeech", code: 1) }
    let audio = AVAudioSession.sharedInstance()
    try audio.setCategory(.record, mode: .measurement, options: [])
    try audio.setActive(true)
    let bufferRequest = SFSpeechAudioBufferRecognitionRequest()
    bufferRequest.requiresOnDeviceRecognition = true
    bufferRequest.shouldReportPartialResults = true
    if #available(iOS 16, *) { bufferRequest.addsPunctuation = true }
    request = bufferRequest
    let engine = AVAudioEngine(); microphone = engine
    let input = engine.inputNode
    let format = input.outputFormat(forBus: 0)
    guard format.sampleRate > 0, format.channelCount > 0 else { throw NSError(domain: "LocalSpeech", code: 2) }
    // Engine startup acknowledges the request; the first actual input buffer
    // proves capture is flowing. Append that buffer before advertising readiness.
    var announcedReady = false // Accessed only by this tap's serial audio callback.
    input.installTap(onBus: 0, bufferSize: 1024, format: format) { [weak self] buffer, _ in
      guard buffer.frameLength > 0 else { return }
      bufferRequest.append(buffer)
      if !announcedReady {
        announcedReady = true
        DispatchQueue.main.async {
          guard let self = self, self.dictation == token, self.request === bufferRequest else { return }
          self.sink?(["type": "dictationReady", "session": token])
        }
      }
    }
    tapInstalled = true
    recognition = recognizer.recognitionTask(with: bufferRequest) { [weak self] result, error in
      DispatchQueue.main.async {
        guard let self = self, self.dictation == token else { return }
        if let value = result {
          self.sink?(["type": "transcript", "session": token, "text": value.bestTranscription.formattedString, "final": value.isFinal])
          if value.isFinal { self.cancelDictation() }
        } else if error != nil { self.cancelDictation(notify: true) }
      }
    }
    engine.prepare(); try engine.start()
  }
  private func cancelDictation(notify: Bool = false) {
    let token = dictation; dictation = nil
    if let engine = microphone { engine.stop(); if tapInstalled { engine.inputNode.removeTap(onBus: 0) } }
    tapInstalled = false
    microphone = nil; request?.endAudio(); request = nil; recognition?.cancel(); recognition = nil
    if token != nil { try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation) }
    if notify, let token = token { sink?(["type": "dictationError", "session": token]) }
  }
}
