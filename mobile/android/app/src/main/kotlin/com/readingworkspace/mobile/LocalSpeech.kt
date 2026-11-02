package com.readingworkspace.mobile

import android.app.Activity
import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.speech.*
import android.view.textclassifier.TextClassificationManager
import android.view.textclassifier.TextLanguage
import io.flutter.plugin.common.*
import java.util.Locale

/** No generic recognizer, network fallback, recording file or provider SDK. */
class LocalSpeech(private val activity: Activity, messenger: BinaryMessenger) : MethodChannel.MethodCallHandler, EventChannel.StreamHandler {
    private val methods = MethodChannel(messenger, "reading_workspace/local_speech")
    private val events = EventChannel(messenger, "reading_workspace/local_speech_events")
    private var sink: EventChannel.EventSink? = null
    private var recognizer: SpeechRecognizer? = null
    private var dictation: String? = null
    private var operation = 0
    private var requestedPlayback: String? = null
    private var pending: (() -> Unit)? = null
    private var pendingResult: MethodChannel.Result? = null
    private var foreground = true
    private var permissionGrantedWhileHidden = false
    private val main = Handler(Looper.getMainLooper())
    private var installedLanguages = emptyList<String>()
    private val inventoryRecognizers = mutableSetOf<SpeechRecognizer>()
    init {
        methods.setMethodCallHandler(this); events.setStreamHandler(this)
        SpeechPlayback.attach(activity.applicationContext)
        SpeechPlayback.emit = { event -> activity.runOnUiThread { sink?.success(event) } }
    }
    override fun onListen(arguments: Any?, eventSink: EventChannel.EventSink) { sink = eventSink }
    override fun onCancel(arguments: Any?) { sink = null }
    private fun emit(type: String, session: String, extra: Map<String, Any?> = emptyMap()) {
        activity.runOnUiThread { sink?.success(mapOf("type" to type, "session" to session) + extra) }
    }
    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        try {
            when (call.method) {
                "voices" -> SpeechPlayback.ready(refresh = true) { ok ->
                    if (!ok) result.error("unavailable", "Offline speech unavailable", null)
                    else result.success(SpeechPlayback.voices(call.argument<String>("locale")))
                }
                "detectLanguage" -> detectLanguage(call.argument<String>("text") ?: "", result)
                "speechDiagnostics" -> SpeechPlayback.ready(refresh = true) { _ ->
                    result.success(mapOf(
                        "device" to "${Build.MANUFACTURER} ${Build.MODEL}",
                        "os" to "Android ${Build.VERSION.RELEASE} (API ${Build.VERSION.SDK_INT})",
                        "localRecognition" to (Build.VERSION.SDK_INT >= 31 && SpeechRecognizer.isOnDeviceRecognitionAvailable(activity)),
                        "recognitionLanguages" to installedLanguages,
                        "recognitionInventoryComplete" to false,
                        "lastPlaybackFailure" to SpeechPlayback.playbackFailure(),
                        "engines" to SpeechPlayback.diagnostics()
                    ))
                }
                "dictationLanguages" -> {
                    if (Build.VERSION.SDK_INT < 33 || !SpeechRecognizer.isOnDeviceRecognitionAvailable(activity) || dictation != null) {
                        result.success(installedLanguages)
                    } else {
                        val local = SpeechRecognizer.createOnDeviceSpeechRecognizer(activity)
                        inventoryRecognizers.add(local)
                        queryInstalled(local) { languages ->
                            if (inventoryRecognizers.remove(local)) local.destroy()
                            if (dictation == null) installedLanguages = languages
                            result.success(languages)
                        }
                    }
                }
                "listen" -> {
                    val ticket = ++operation
                    requestedPlayback = call.argument<String>("session")
                    cancelDictation()
                    SpeechPlayback.ready { ok ->
                        if (operation != ticket) { result.error("cancelled", "Listening cancelled", null); return@ready }
                        if (!ok) result.error("unavailable", "Offline speech unavailable", null)
                        else try { SpeechPlayback.listen(call.arguments as Map<*, *>); result.success(null) }
                        catch (_: Exception) { SpeechPlayback.startFailed(); result.error("playback_failed", "Offline playback could not start", null) }
                    }
                }
                "listenFiles" -> {
                    operation++; requestedPlayback = call.argument<String>("session"); cancelDictation()
                    try { SpeechPlayback.listenFiles(call.arguments as Map<*, *>); result.success(null) }
                    catch (_: Exception) { SpeechPlayback.startFailed(); result.error("playback_failed", "Local playback could not start", null) }
                }
                "audioFile" -> { SpeechPlayback.audioFile(call.arguments as Map<*, *>); result.success(null) }
                "pause" -> { SpeechPlayback.pause(call.argument<String>("session")); result.success(null) }
                "resume" -> { SpeechPlayback.resume(call.argument<String>("session")); result.success(null) }
                "stop" -> {
                    val expected = call.argument<String>("session")
                    if (expected == requestedPlayback) { operation++; requestedPlayback = null }
                    SpeechPlayback.stop(expected); result.success(null)
                }
                "stopAll" -> { operation++; requestedPlayback = null; cancelDictation(true); SpeechPlayback.stop(); result.success(null) }
                "speechSettings" -> {
                    SpeechPlayback.stop(); cancelDictation(true)
                    try { activity.startActivity(Intent(if (call.argument<String>("kind") == "dictation") android.provider.Settings.ACTION_VOICE_INPUT_SETTINGS else "com.android.settings.TTS_SETTINGS")) }
                    catch (_: android.content.ActivityNotFoundException) { activity.startActivity(Intent(android.provider.Settings.ACTION_SETTINGS)) }
                    result.success(null)
                }
                "speechStatus" -> result.success(mapOf(
                    "device" to "${Build.MANUFACTURER} ${Build.MODEL}",
                    "os" to "Android ${Build.VERSION.RELEASE} (API ${Build.VERSION.SDK_INT})",
                    "localRecognition" to (Build.VERSION.SDK_INT >= 31 && SpeechRecognizer.isOnDeviceRecognitionAvailable(activity))
                ))
                "dictationAvailable" -> result.success(Build.VERSION.SDK_INT >= 31 && SpeechRecognizer.isOnDeviceRecognitionAvailable(activity))
                "dictate" -> {
                    cancelDictation(); SpeechPlayback.pause()
                    // Do not leave an optional picker probe competing for the
                    // same OEM recognition service when capture begins.
                    inventoryRecognizers.toList().forEach { it.destroy() }; inventoryRecognizers.clear()
                    val session = call.argument<String>("session") ?: throw IllegalArgumentException()
                    val locale = call.argument<String>("locale") ?: throw IllegalArgumentException()
                    if (Build.VERSION.SDK_INT < 31 || !SpeechRecognizer.isOnDeviceRecognitionAvailable(activity)) {
                        result.error("local_recognizer_missing", "On-device recognition unavailable", null); return
                    }
                    dictation = session
                    val begin = {
                        if (dictation == session) startRecognition(session, locale, result)
                        else result.error("cancelled", "Dictation cancelled", null)
                    }
                    if (activity.checkSelfPermission(Manifest.permission.RECORD_AUDIO) != PackageManager.PERMISSION_GRANTED) {
                        pending = begin; pendingResult = result
                        emit("dictationPermission", session, mapOf("active" to true))
                        activity.requestPermissions(arrayOf(Manifest.permission.RECORD_AUDIO), 8031)
                    } else begin()
                }
                "finishDictation" -> {
                    if (call.argument<String>("session") == dictation) recognizer?.stopListening()
                    result.success(null)
                }
                "cancelDictation" -> {
                    if (call.argument<String>("session") == dictation) cancelDictation()
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        } catch (_: Exception) { result.error("unavailable", "Local speech unavailable", null) }
    }
    fun permissionResult(request: Int, results: IntArray): Boolean {
        if (request != 8031) return false
        val start = pending; val result = pendingResult; pending = null; pendingResult = null
        if (!foreground && results.firstOrNull() == PackageManager.PERMISSION_GRANTED && start != null) {
            // Permission results may precede onStart when its system activity
            // closes. Wait for visibility, retaining explicit cancellation.
            pending = start; pendingResult = result; permissionGrantedWhileHidden = true
            return true
        }
        dictation?.let { emit("dictationPermission", it, mapOf("active" to false)) }
        if (!foreground) { dictation = null; result?.error("cancelled", "Dictation cancelled in background", null) }
        else if (results.firstOrNull() == PackageManager.PERMISSION_GRANTED) start?.invoke()
        else { dictation = null; result?.error("permission", "Microphone access denied", null) }
        return true
    }
    fun foregrounded() {
        foreground = true
        if (permissionGrantedWhileHidden) {
            permissionGrantedWhileHidden = false
            val start = pending; pending = null; pendingResult = null
            dictation?.let { emit("dictationPermission", it, mapOf("active" to false)) }
            start?.invoke()
        }
    }
    fun backgrounded() {
        foreground = false
        // A system permission activity can stop our activity. There is no active
        // microphone yet; let its result resolve, but never start while hidden.
        if (pendingResult == null) cancelDictation(true)
    }
    private fun recognitionIntent() = Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH)
        .putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL, RecognizerIntent.LANGUAGE_MODEL_FREE_FORM)
        .putExtra(RecognizerIntent.EXTRA_PARTIAL_RESULTS, true)
        .putExtra(RecognizerIntent.EXTRA_MAX_RESULTS, 1)
        .putExtra(RecognizerIntent.EXTRA_PREFER_OFFLINE, true)

    private fun queryInstalled(local: SpeechRecognizer, requestedLocale: String? = null, callback: (List<String>) -> Unit) {
        if (Build.VERSION.SDK_INT < 33) { callback(emptyList()); return }
        var completed = false
        lateinit var timeout: Runnable
        fun complete(languages: List<String>) {
            if (completed) return
            completed = true; main.removeCallbacks(timeout)
            callback(languages.map { SpeechLocales.canonical(it) }.filter { it.isNotEmpty() }.distinct())
        }
        timeout = Runnable { complete(emptyList()) }; main.postDelayed(timeout, 1_500)
        try {
            val intent = recognitionIntent()
            if (requestedLocale != null) intent.putExtra(RecognizerIntent.EXTRA_LANGUAGE, requestedLocale)
            local.checkRecognitionSupport(intent, activity.mainExecutor, object : RecognitionSupportCallback {
                override fun onSupportResult(support: RecognitionSupport) { complete(support.installedOnDeviceLanguages) }
                override fun onError(error: Int) { complete(emptyList()) }
            })
        } catch (_: Exception) { complete(emptyList()) }
    }

    private fun detectLanguage(text: String, result: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT < 29 || text.isBlank()) { result.success(null); return }
        // OS language identification, no provider, HTTP, event logging or download.
        val classifier = activity.getSystemService(TextClassificationManager::class.java).textClassifier
        Thread {
            val language = try {
                val end = text.offsetByCodePoints(0, minOf(4_000, text.codePointCount(0, text.length)))
                val detected = classifier.detectLanguage(TextLanguage.Request.Builder(text.substring(0, end)).build())
                if (detected.localeHypothesisCount > 0) {
                    val first = detected.getLocale(0)
                    if (detected.getConfidenceScore(first) >= .5f) first.toLanguageTag() else null
                } else null
            } catch (_: Exception) { null }
            main.post { result.success(language) }
        }.start()
    }

    private fun startRecognition(session: String, locale: String, result: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT < 31) return
        if (!foreground) { cancelDictation(); result.error("cancelled", "Dictation cancelled in background", null); return }
        if (locale == "auto" && Build.VERSION.SDK_INT < 34) {
            cancelDictation(); result.error("auto_dictation_unavailable", "Choose a dictation language on this device", null); return
        }
        try {
            val local = SpeechRecognizer.createOnDeviceSpeechRecognizer(activity)
            recognizer = local
            var language = SpeechLocales.canonical(if (locale == "auto") Locale.getDefault().toLanguageTag() else locale)
            var retried = false
            var heardSpeech = false
            fun intent(): Intent {
                val intent = recognitionIntent().putExtra(RecognizerIntent.EXTRA_LANGUAGE, language)
                if (locale == "auto" && Build.VERSION.SDK_INT >= 34) {
                    intent.putExtra(RecognizerIntent.EXTRA_ENABLE_LANGUAGE_DETECTION, true)
                        .putExtra(RecognizerIntent.EXTRA_ENABLE_LANGUAGE_SWITCH, RecognizerIntent.LANGUAGE_SWITCH_BALANCED)
                    if (installedLanguages.isNotEmpty()) {
                        intent.putStringArrayListExtra(RecognizerIntent.EXTRA_LANGUAGE_DETECTION_ALLOWED_LANGUAGES, ArrayList(installedLanguages))
                            .putStringArrayListExtra(RecognizerIntent.EXTRA_LANGUAGE_SWITCH_ALLOWED_LANGUAGES, ArrayList(installedLanguages))
                    }
                }
                return intent
            }
            local.setRecognitionListener(object : RecognitionListener {
                override fun onReadyForSpeech(params: Bundle?) {
                    if (dictation == session && recognizer === local) emit("dictationReady", session)
                }
                override fun onBeginningOfSpeech() { heardSpeech = true }
                override fun onRmsChanged(rmsdB: Float) {}
                override fun onBufferReceived(buffer: ByteArray?) {} // Never retain PCM.
                override fun onEndOfSpeech() {}
                override fun onEvent(eventType: Int, params: Bundle?) {}
                override fun onError(error: Int) {
                    if (dictation != session) return
                    // Older/OEM inventories sometimes omit usable generic packs.
                    // Retry the same language without the region, once, before speech.
                    if (locale != "auto" && !retried && !heardSpeech && language.contains('-') &&
                        (error == SpeechRecognizer.ERROR_LANGUAGE_UNAVAILABLE || error == SpeechRecognizer.ERROR_LANGUAGE_NOT_SUPPORTED)) {
                        retried = true; language = language.substringBefore('-')
                        main.postDelayed({
                            if (dictation == session && recognizer === local) {
                                try { local.startListening(intent()) }
                                catch (_: Exception) { emit("dictationError", session); cancelDictation() }
                            }
                        }, 150)
                        return
                    }
                    val code = if (locale == "auto" && error == SpeechRecognizer.ERROR_LANGUAGE_NOT_SUPPORTED) "auto_dictation_unavailable" else recognitionCode(error)
                    emit("dictationError", session, mapOf("code" to code)); cancelDictation()
                }
                override fun onPartialResults(results: Bundle?) { transcript(results, false) }
                override fun onResults(results: Bundle?) { transcript(results, true) }
                private fun transcript(results: Bundle?, final: Boolean) {
                    if (dictation != session) return
                    val text = results?.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION)?.firstOrNull() ?: ""
                    emit("transcript", session, mapOf("text" to text, "final" to final))
                    if (final) cancelDictation()
                }
            })
            queryInstalled(local, language) { installed ->
                if (dictation != session || recognizer !== local) { result.error("cancelled", "Dictation cancelled", null); return@queryInstalled }
                if (!foreground) { cancelDictation(); result.error("cancelled", "Dictation cancelled in background", null); return@queryInstalled }
                installedLanguages = installed
                language = SpeechLocales.installedLocale(language, installed)
                if (locale == "auto" && installed.isNotEmpty() && language !in installed) language = installed.first()
                // startListening only queues startup; the microphone is ready
                // when onReadyForSpeech arrives, not when this method returns.
                try { local.startListening(intent()); result.success(mapOf("awaitsReady" to true)) }
                catch (_: Exception) { cancelDictation(); result.error("unavailable", "On-device recognition unavailable", null) }
            }
        } catch (_: Exception) { cancelDictation(); result.error("unavailable", "On-device recognition unavailable", null) }
    }
    private fun recognitionCode(error: Int): String = when (error) {
        SpeechRecognizer.ERROR_INSUFFICIENT_PERMISSIONS -> "permission"
        SpeechRecognizer.ERROR_LANGUAGE_UNAVAILABLE -> "assets"
        SpeechRecognizer.ERROR_LANGUAGE_NOT_SUPPORTED -> "unsupported_locale"
        SpeechRecognizer.ERROR_NO_MATCH, SpeechRecognizer.ERROR_SPEECH_TIMEOUT -> "no_speech"
        SpeechRecognizer.ERROR_RECOGNIZER_BUSY -> "recognizer_busy"
        SpeechRecognizer.ERROR_AUDIO -> "audio_error"
        else -> "unavailable"
    }
    fun cancelDictation(notify: Boolean = false) {
        val previous = dictation
        dictation = null
        if (notify && previous != null) emit("dictationError", previous)
        pending = null
        permissionGrantedWhileHidden = false
        pendingResult?.error("cancelled", "Dictation cancelled", null); pendingResult = null
        recognizer?.cancel(); recognizer?.destroy(); recognizer = null
    }
    fun close() {
        // Generated playback needs the Flutter inference worker. OS TTS keeps
        // its existing service ownership when an activity detaches.
        SpeechPlayback.stopGenerated()
        operation++; cancelDictation(true); SpeechPlayback.emit = null
        inventoryRecognizers.toList().forEach { it.destroy() }; inventoryRecognizers.clear()
        methods.setMethodCallHandler(null); events.setStreamHandler(null); sink = null
    }
}
