package com.readingworkspace.mobile

import android.app.Activity
import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.os.Bundle
import android.speech.*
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
                    else result.success(SpeechPlayback.voices(call.argument<String>("locale") ?: "en-US"))
                }
                "listen" -> {
                    val ticket = ++operation
                    requestedPlayback = call.argument<String>("session")
                    cancelDictation()
                    SpeechPlayback.ready { ok ->
                        if (operation != ticket) { result.error("cancelled", "Listening cancelled", null); return@ready }
                        if (!ok) result.error("unavailable", "Offline speech unavailable", null)
                        else try { SpeechPlayback.listen(call.arguments as Map<*, *>); result.success(null) }
                        catch (_: Exception) { SpeechPlayback.stop(); result.error("unavailable", "Offline speech unavailable", null) }
                    }
                }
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
                    try { activity.startActivity(Intent("com.android.settings.TTS_SETTINGS")) }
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
        if (results.firstOrNull() == PackageManager.PERMISSION_GRANTED) start?.invoke()
        else { dictation = null; result?.error("permission", "Microphone access denied", null) }
        return true
    }
    private fun startRecognition(session: String, locale: String, result: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT < 31) return
        try {
            val local = SpeechRecognizer.createOnDeviceSpeechRecognizer(activity)
            recognizer = local
            local.setRecognitionListener(object : RecognitionListener {
                override fun onReadyForSpeech(params: Bundle?) {}
                override fun onBeginningOfSpeech() {}
                override fun onRmsChanged(rmsdB: Float) {}
                override fun onBufferReceived(buffer: ByteArray?) {} // Never retain PCM.
                override fun onEndOfSpeech() {}
                override fun onEvent(eventType: Int, params: Bundle?) {}
                override fun onError(error: Int) {
                    if (dictation != session) return
                    emit("dictationError", session, mapOf("code" to recognitionCode(error))); cancelDictation()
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
            val intent = Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH)
                .putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL, RecognizerIntent.LANGUAGE_MODEL_FREE_FORM)
                .putExtra(RecognizerIntent.EXTRA_LANGUAGE, SpeechLocales.canonical(locale))
                .putExtra(RecognizerIntent.EXTRA_PARTIAL_RESULTS, true)
                .putExtra(RecognizerIntent.EXTRA_MAX_RESULTS, 1)
            // Starting the dedicated local service is authoritative. OEM support
            // inventories can be empty/stale even with usable installed assets.
            // Do not gate capture on that optional query or use a generic service.
            local.startListening(intent.putExtra(RecognizerIntent.EXTRA_PREFER_OFFLINE, true))
            result.success(null)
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
        pendingResult?.error("cancelled", "Dictation cancelled", null); pendingResult = null
        recognizer?.cancel(); recognizer?.destroy(); recognizer = null
    }
    fun close() {
        operation++; cancelDictation(true); SpeechPlayback.emit = null
        methods.setMethodCallHandler(null); events.setStreamHandler(null); sink = null
    }
}
