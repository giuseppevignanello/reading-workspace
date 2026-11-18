package com.quolivra.app

import android.app.*
import android.content.*
import android.content.pm.ServiceInfo
import android.media.*
import android.media.session.MediaSession
import android.media.session.PlaybackState
import android.os.*
import android.speech.tts.TextToSpeech
import android.speech.tts.UtteranceProgressListener
import android.speech.tts.Voice
import java.util.Locale
import java.io.File

/** Owns direct OS playback, including sentence progression while Flutter is idle. */
object SpeechPlayback {
    private lateinit var context: Context
    private val main = Handler(Looper.getMainLooper())
    private var engine: TextToSpeech? = null
    private var initialized: Boolean? = null
    private var initializing = false
    private val engines = linkedMapOf<String, TextToSpeech>()
    private val labels = mutableMapOf<String, String>()
    private val engineStatus = linkedMapOf<String, String>()
    private val waiting = mutableListOf<(Boolean) -> Unit>()
    var emit: ((Map<String, Any?>) -> Unit)? = null
    private var session: String? = null
    private var chunks = emptyList<String>()
    private var fileMode = false
    private var fileCount = 0
    private val audioFiles = mutableMapOf<Int, String>()
    private var player: MediaPlayer? = null
    private var preparedPlayer: MediaPlayer? = null
    private var preparedIndex = -1
    private var nextReady = false
    private var waitingForFile: Runnable? = null
    private var index = 0
    private var generation = 0
    private var attempts: SpeechVoiceFallback? = null
    private var activeVoice: String? = null
    private var requestedLocale = ""
    private var speechRate = 1f
    private var utteranceStarted = false
    private var lastFailure: Map<String, Any?>? = null
    private val attemptFailures = mutableListOf<Map<String, Any?>>()
    fun playbackFailure(): Map<String, Any?>? = lastFailure
    fun startFailed() { fail("playback_failed", "request_or_service_start") }
    private var paused = false
    private var timer: Runnable? = null
    private var focusRequest: AudioFocusRequest? = null
    private var playbackWakeLock: PowerManager.WakeLock? = null
    private val focusListener = AudioManager.OnAudioFocusChangeListener { change -> if (change < 0) main.post { pause() } }
    private val manager get() = context.getSystemService(Context.AUDIO_SERVICE) as AudioManager
    fun attach(app: Context) { context = app }
    fun ready(refresh: Boolean = false, callback: (Boolean) -> Unit) {
        // Refresh every installed engine: Samsung and Google keep separate packs.
        if (refresh && initialized != null && session == null) {
            stop(); (engines.values.toSet() + listOfNotNull(engine)).forEach { it.shutdown() }
            engines.clear(); labels.clear(); engineStatus.clear(); engine = null; initialized = null
        }
        initialized?.let { callback(it); return }
        waiting.add(callback)
        if (initializing) return
        initializing = true
        // Discover packages independently of a possibly hung default engine.
        val available = context.packageManager.queryIntentServices(Intent(TextToSpeech.Engine.INTENT_ACTION_TTS_SERVICE), 0)
        val names = available.map { it.serviceInfo.packageName }.distinct()
        available.forEach { labels[it.serviceInfo.packageName] = it.loadLabel(context.packageManager).toString() }
        var remaining = names.size
        fun complete() {
            initializing = false
            initialized = engines.isNotEmpty()
            val callbacks = waiting.toList(); waiting.clear()
            callbacks.forEach { it(initialized == true) }
        }
        if (remaining == 0) { complete(); return }
        // Bind concurrently with individual deadlines: one broken OEM engine
        // must not hide working voices from the other installed engine.
        names.forEach { name ->
            engineStatus[name] = "initializing"
            var candidate: TextToSpeech? = null
            var finished = false
            lateinit var timeout: Runnable
            fun finish(ok: Boolean) {
                if (finished) return
                finished = true; main.removeCallbacks(timeout)
                engineStatus[name] = if (ok) "ready" else "unavailable_or_timeout"
                if (ok && candidate != null) {
                    engines[name] = candidate!!; observe(candidate!!)
                } else candidate?.shutdown()
                remaining--
                if (remaining == 0) complete()
            }
            timeout = Runnable { finish(false) }
            main.postDelayed(timeout, 4_000)
            try { candidate = TextToSpeech(context, { code -> main.post { finish(code == TextToSpeech.SUCCESS) } }, name) }
            catch (_: Exception) { finish(false) }
        }
    }
    /** Explicit local diagnostics: no source text, microphone data or logging. */
    private fun exclusion(voice: Voice): String = SpeechLocales.offlineExclusion(
        voice.locale, voice.isNetworkConnectionRequired,
        voice.features.orEmpty().contains(TextToSpeech.Engine.KEY_FEATURE_NOT_INSTALLED)
    )
    fun diagnostics(): List<Map<String, Any>> = engineStatus.map { (name, status) ->
        val tts = engines[name]
        val reported = try {
            tts?.voices?.map { voice -> mapOf(
                "voice" to voice.name,
                "rawLocale" to voice.locale.toString(),
                "locale" to SpeechLocales.canonical(voice.locale),
                "excludedReason" to exclusion(voice),
                "networkRequired" to voice.isNetworkConnectionRequired,
                "notInstalled" to voice.features.orEmpty().contains(TextToSpeech.Engine.KEY_FEATURE_NOT_INSTALLED)
            ) }
        } catch (_: Exception) { null }
        mapOf("engine" to name, "label" to (labels[name] ?: name),
            "status" to status, "inventoryKnown" to (reported != null),
            "voices" to (reported ?: emptyList()))
    }
    private fun observe(tts: TextToSpeech) {
        tts.setOnUtteranceProgressListener(object : UtteranceProgressListener() {
            override fun onStart(id: String?) { main.post { if (session != null && id == utteranceId()) { utteranceStarted = true; event("playing") } } }
            override fun onDone(id: String?) { main.post {
                if (id != utteranceId() || paused || session == null) return@post
                if (index + 1 < chunks.size) { index++; speak() }
                else { event("completed"); stopInternal() }
            } }
            @Deprecated("Deprecated in Java")
            override fun onError(id: String?) { playbackError(id, null) }
            override fun onError(id: String?, errorCode: Int) { playbackError(id, errorCode) }
        })
    }
    fun voices(locale: String? = null): List<Map<String, String>> = engines.flatMap { (name, tts) ->
        try {
            tts.voices.orEmpty()
                .filter { exclusion(it).isEmpty() && (locale == null || SpeechLocales.voiceRank(locale, SpeechLocales.canonical(it.locale)) >= 0) }
                .map { mapOf("id" to "$name::${it.name}", "name" to "${labels[name] ?: name} · ${it.name}", "locale" to SpeechLocales.canonical(it.locale), "languageName" to Locale.forLanguageTag(SpeechLocales.canonical(it.locale)).getDisplayName(Locale.getDefault())) }
        } catch (_: Exception) { emptyList() }
    }.sortedWith(compareBy({ if (locale == null) 0 else SpeechLocales.voiceRank(locale, it["locale"]!!) }, { it["name"] }))
    fun listen(args: Map<*, *>) {
        stop()
        lastFailure = null; attemptFailures.clear()
        val voiceId = args["voice"] as String
        val locale = args["locale"] as String
        require(voices(locale).any { it["id"] == voiceId })
        val inventory = engines.flatMap { (name, tts) ->
            try { tts.voices.orEmpty().map { v -> SpeechVoiceFallback.Candidate(
                "$name::${v.name}", SpeechLocales.canonical(v.locale), v.isNetworkConnectionRequired,
                v.features.orEmpty().contains(TextToSpeech.Engine.KEY_FEATURE_NOT_INSTALLED)
            ) } } catch (_: Exception) { emptyList() }
        }
        attempts = SpeechVoiceFallback(locale, voiceId, inventory)
        requestedLocale = locale
        speechRate = (args["rate"] as Number).toFloat().coerceIn(.75f, 2f)
        chunks = (args["chunks"] as List<*>).map { it as String }
        require(chunks.isNotEmpty() && chunks.all { it.isNotBlank() && it.length < TextToSpeech.getMaxSpeechInputLength() })
        index = (args["index"] as Number).toInt().coerceIn(chunks.indices)
        session = args["session"] as String; paused = false
        if (!selectNextVoice()) { fail("playback_voice_rejected", "set_voice"); return }
        // Start only from an explicit foreground user action.
        val intent = Intent(context, SpeechPlaybackService::class.java)
        if (Build.VERSION.SDK_INT >= 26) context.startForegroundService(intent) else context.startService(intent)
        val minutes = (args["sleepMinutes"] as? Number)?.toLong() ?: 0
        if (minutes > 0) { timer = Runnable { stop() }; main.postDelayed(timer!!, minutes.coerceAtMost(60) * 60_000) }
    }
    /** WAVs are generated on the local inference worker, never downloaded audio. */
    fun listenFiles(args: Map<*, *>) {
        stop()
        fileCount = (args["count"] as Number).toInt()
        require(fileCount > 0)
        index = (args["index"] as Number).toInt().coerceIn(0, fileCount - 1)
        session = args["session"] as String
        activeVoice = args["voice"] as String
        // Both Piper and the shared Supertonic pack produce local WAV files.
        // Supertonic must be accepted before Dart starts model loading;
        // rejecting its identifier makes every language/mood fail early.
        require(activeVoice!!.startsWith("local-piper:") ||
            activeVoice!!.startsWith("local-supertonic:"))
        speechRate = (args["rate"] as Number).toFloat().coerceIn(.75f, 2f)
        fileMode = true; paused = false
        val intent = Intent(context, SpeechPlaybackService::class.java)
        if (Build.VERSION.SDK_INT >= 26) context.startForegroundService(intent) else context.startService(intent)
        val minutes = (args["sleepMinutes"] as? Number)?.toLong() ?: 0
        if (minutes > 0) { timer = Runnable { stop() }; main.postDelayed(timer!!, minutes.coerceAtMost(60) * 60_000) }
    }
    private fun validatedAudioPath(path: String): String {
        val file = File(path).canonicalFile
        require(file.path.startsWith(context.cacheDir.canonicalPath + "/reading-voice-") &&
            file.extension == "wav" && file.isFile && file.length() in 45..8_000_000)
        return file.path
    }
    fun audioFile(args: Map<*, *>) {
        if (!fileMode || args["session"] != session) return
        val position = (args["index"] as Number).toInt()
        if (position !in index..minOf(index + 6, fileCount - 1)) return
        audioFiles[position] = validatedAudioPath(args["path"] as String)
        if (position == index && player == null && !paused) speak()
        else prepareNextFile()
    }
    private fun clearPlayer() {
        preparedPlayer?.release(); preparedPlayer = null; preparedIndex = -1; nextReady = false
        waitingForFile?.let { main.removeCallbacks(it) }; waitingForFile = null
        player?.let { it.setOnCompletionListener(null); it.setOnErrorListener(null); it.release() }
        player = null
    }
    private fun playFile() {
        val ready = if (preparedIndex == index && nextReady) preparedPlayer else null
        if (ready != null) { preparedPlayer = null; preparedIndex = -1; nextReady = false }
        clearPlayer()
        audioFiles.keys.toList().filter { it < index || it > index + 6 }.forEach { audioFiles.remove(it) }
        val path = audioFiles[index]
        if (path == null || !File(path).isFile) {
            audioFiles.remove(index)
            event("audioRequest")
            val expected = utteranceId()
            waitingForFile = Runnable {
                if (session != null && !paused && utteranceId() == expected && player == null)
                    fail("playback_synthesis", "local_audio_timeout")
            }
            // Match the bounded Dart local-voice preparation window, including cold model load.
            main.postDelayed(waitingForFile!!, 120_000)
            return
        }
        val expected = utteranceId()
        try {
            val media = ready ?: MediaPlayer(); player = media
            if (ready == null) {
                media.setAudioAttributes(AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_MEDIA)
                    .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH).build())
                media.setDataSource(path)
            }
            media.setOnPreparedListener {
                if (player !== it || paused || utteranceId() != expected) return@setOnPreparedListener
                it.start(); utteranceStarted = true; event("playing"); prepareNextFile()
            }
            media.setOnCompletionListener {
                if (player !== it || paused || utteranceId() != expected) return@setOnCompletionListener
                it.setOnCompletionListener(null); it.setOnErrorListener(null); it.release(); player = null
                if (index + 1 < fileCount) { index++; speak() }
                else { event("completed"); stopInternal() }
            }
            media.setOnErrorListener { _, _, _ ->
                if (utteranceId() == expected) fail("playback_output", "local_audio")
                true
            }
            if (ready != null) {
                media.start(); utteranceStarted = true; event("playing"); prepareNextFile()
            } else media.prepareAsync()
        } catch (_: Exception) { fail("playback_output", "local_audio") }
    }
    private fun prepareNextFile() {
        if (!fileMode || paused || player == null || preparedPlayer != null || index + 1 >= fileCount) return
        val path = audioFiles[index + 1] ?: return
        val next = MediaPlayer()
        try {
            preparedPlayer = next; preparedIndex = index + 1; nextReady = false
            next.setAudioAttributes(AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_MEDIA)
                .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH).build())
            next.setDataSource(path)
            next.setOnPreparedListener { if (preparedPlayer === it) nextReady = true }
            next.setOnErrorListener { media, _, _ ->
                if (preparedPlayer === media) {
                    preparedPlayer = null; preparedIndex = -1; nextReady = false; media.release()
                }
                true
            }
            next.prepareAsync()
        } catch (_: Exception) {
            next.release(); preparedPlayer = null; preparedIndex = -1; nextReady = false
        }
    }
    private fun queue(tts: TextToSpeech) = object : SpeechQueue.Port<Voice> {
        override fun stop() { tts.stop() }
        override fun selectVoice(voice: Voice): Int = tts.setVoice(voice)
        override fun speak(text: String, queueMode: Int, utteranceId: String): Int =
            tts.speak(text, queueMode, null, utteranceId)
    }
    private fun selectNextVoice(): Boolean {
        while (true) {
            val candidate = attempts?.next() ?: return false
            if (activateVoice(candidate.id)) return true
        }
    }
    private fun activateVoice(voiceId: String): Boolean {
        val tts = engines[voiceId.substringBefore("::")] ?: return false
        activeVoice = voiceId
        var stage = "voice_inventory"
        try {
            val voice = tts.voices.orEmpty().firstOrNull { it.name == voiceId.substringAfter("::") } ?: return false
            // Recheck live eligibility before every attempt; never call setLanguage,
            // which can select/download a different default voice for that locale.
            if (exclusion(voice).isNotEmpty()) return false
            stage = "set_voice"
            // Android setVoice serializes the supplied Locale to ISO-3 fields.
            // A malformed OEM Locale can match our picker after normalization
            // but still send an empty language to synthesis if passed unchanged.
            val normalized = SpeechLocales.synthesisLocale(voice.locale)
            val synthesisVoice = if (normalized == voice.locale) voice else Voice(
                voice.name, normalized, voice.quality, voice.latency,
                voice.isNetworkConnectionRequired, voice.features.orEmpty()
            )
            if (engine !== tts) engine?.stop()
            val activation = SpeechQueue.activate(queue(tts), synthesisVoice)
            if (activation != TextToSpeech.SUCCESS) { recordAttempt(stage, activation); return false }
            stage = "verify_voice"
            val actual = tts.voice
            if (actual == null) { recordAttempt(stage); return false }
            if (actual.name != voice.name || exclusion(actual).isNotEmpty() ||
                SpeechLocales.voiceRank(requestedLocale, SpeechLocales.canonical(actual.locale)) < 0) { recordAttempt(stage); return false }
            stage = "audio_attributes"
            if (tts.setAudioAttributes(AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_MEDIA)
                .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH).build()) != TextToSpeech.SUCCESS) { recordAttempt(stage); return false }
            stage = "speech_rate"
            if (tts.setSpeechRate(speechRate) != TextToSpeech.SUCCESS) { recordAttempt(stage); return false }
            engine = tts; activeVoice = voiceId
            return true
        } catch (_: Exception) { recordAttempt(stage); return false }
    }
    private fun recordAttempt(stage: String, code: Int? = null) {
        if (attemptFailures.size < 20) attemptFailures.add(mapOf("voice" to activeVoice, "stage" to stage, "errorCode" to code))
    }
    private fun playbackError(id: String?, code: Int?) { main.post {
        if (session == null || id != utteranceId()) return@post
        val reason = when (code) {
            TextToSpeech.ERROR_NOT_INSTALLED_YET -> "playback_assets"
            TextToSpeech.ERROR_OUTPUT -> "playback_output"
            TextToSpeech.ERROR_SERVICE -> "playback_service"
            else -> "playback_synthesis"
        }
        recordAttempt("synthesis", code)
        // Retry only before audio starts: never repeat a partly spoken sentence.
        if (!utteranceStarted && reason != "playback_output" && selectNextVoice()) speak()
        else fail(reason, "synthesis", code)
    } }
    private fun fail(reason: String, stage: String, code: Int? = null) {
        lastFailure = mapOf("reason" to reason, "stage" to stage, "voice" to activeVoice, "errorCode" to code, "attempts" to attemptFailures.toList())
        event("error", mapOf("reason" to reason))
        stopInternal()
    }
    private fun utteranceId() = "$session:$index:$generation"
    private fun speak() {
        if (session == null || paused) return
        generation++
        utteranceStarted = false
        // Only actual user-started playback holds a bounded CPU wake lock.
        // Refresh at sentence boundaries so the next utterance can start while
        // the display is off; never hold this lock during dictation or pause.
        if (playbackWakeLock == null) {
            playbackWakeLock = (context.getSystemService(Context.POWER_SERVICE) as PowerManager)
                .newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "Quolivra:LocalSpeech")
                .apply { setReferenceCounted(false) }
        }
        playbackWakeLock?.acquire(10 * 60_000L)
        if (fileMode) { playFile(); return }
        val accepted = try { engine?.let { SpeechQueue.enqueue(queue(it), chunks[index], utteranceId()) } == TextToSpeech.SUCCESS }
            catch (_: Exception) { false }
        if (!accepted) playbackError(utteranceId(), null)
    }
    fun pause(expected: String? = null) {
        if (expected != null && expected != session) return
        if (session == null || paused) return
        paused = true; generation++; engine?.stop(); clearPlayer(); releaseWakeLock(); abandonFocus(); event("paused")
    }
    fun resume(expected: String? = null) {
        if (expected != null && expected != session) return
        if (session == null || !paused) return
        // Notification action or foreground UI is an explicit resume request.
        val intent = Intent(context, SpeechPlaybackService::class.java)
        if (Build.VERSION.SDK_INT >= 26) context.startForegroundService(intent) else context.startService(intent)
        paused = false // Service takes focus only after entering the foreground.
    }
    fun serviceSession(): String? = session
    fun stopGenerated() { if (fileMode) stop() }
    fun serviceDestroyed(expected: String?) {
        if (expected != null && expected == session) pause()
    }
    fun beginPlayback() {
        if (session == null) return
        if (!takeFocus()) { fail("playback_audio_focus", "audio_focus"); return }
        if (fileMode) { paused = false; speak(); return }
        // Pause can have cancelled a pending loadVoice before the first audio.
        // Reload after stopping, then append; never flush this fresh load.
        val selected = activeVoice
        if (selected == null || !activateVoice(selected)) { fail("playback_voice_rejected", "resume_voice"); return }
        paused = false; speak() // Resume restarts the current sentence.
    }
    fun skip(delta: Int) {
        if (session == null) return
        index = (index + delta).coerceIn(0, (if (fileMode) fileCount else chunks.size) - 1)
        if (fileMode) {
            generation++; clearPlayer()
            if (paused) event("paused") else speak()
            return
        }
        if (paused) event("paused") else {
            // Invalidate old callbacks, stop old audio, then reload the selected
            // voice before appending. A skip can arrive while loadVoice is pending.
            generation++
            val selected = activeVoice
            if (selected != null && activateVoice(selected)) speak()
            else fail("playback_voice_rejected", "skip_voice")
        }
    }
    fun stop(expected: String? = null) {
        if (expected != null && expected != session) return
        if (session != null) event("stopped")
        stopInternal()
    }
    private fun stopInternal() {
        generation++; engine?.stop(); clearPlayer(); releaseWakeLock(); abandonFocus()
        timer?.let { main.removeCallbacks(it) }; timer = null
        session = null; chunks = emptyList(); paused = false
        attempts = null; activeVoice = null
        fileMode = false; fileCount = 0; audioFiles.clear()
        context.stopService(Intent(context, SpeechPlaybackService::class.java))
    }
    private fun releaseWakeLock() {
        playbackWakeLock?.let { if (it.isHeld) it.release() }
    }
    private fun takeFocus(): Boolean {
        val status = if (Build.VERSION.SDK_INT >= 26) {
            val request = AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN)
                .setAudioAttributes(AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_MEDIA).setContentType(AudioAttributes.CONTENT_TYPE_SPEECH).build())
                .setOnAudioFocusChangeListener(focusListener).setWillPauseWhenDucked(true).build()
            focusRequest = request; manager.requestAudioFocus(request)
        } else { @Suppress("DEPRECATION") manager.requestAudioFocus(focusListener, AudioManager.STREAM_MUSIC, AudioManager.AUDIOFOCUS_GAIN) }
        return status == AudioManager.AUDIOFOCUS_REQUEST_GRANTED
    }
    private fun abandonFocus() {
        if (Build.VERSION.SDK_INT >= 26) focusRequest?.let { manager.abandonAudioFocusRequest(it) }
        else { @Suppress("DEPRECATION") manager.abandonAudioFocus(focusListener) }
        focusRequest = null
    }
    private fun event(type: String, extra: Map<String, Any?> = emptyMap()) {
        emit?.invoke(mapOf("type" to type, "session" to session, "index" to index, "voice" to activeVoice) + extra)
        SpeechPlaybackService.current?.update(type == "playing" || type == "audioRequest")
    }
}

class SpeechPlaybackService : Service() {
    companion object { var current: SpeechPlaybackService? = null }
    private lateinit var media: MediaSession
    private var servedSession: String? = null
    private val noisy = object : BroadcastReceiver() {
        override fun onReceive(context: Context?, intent: Intent?) { SpeechPlayback.pause() }
    }
    override fun onCreate() {
        super.onCreate(); current = this
        media = MediaSession(this, "Quolivra")
        media.setCallback(object : MediaSession.Callback() {
            override fun onPlay() { SpeechPlayback.resume() }
            override fun onPause() { SpeechPlayback.pause() }
            override fun onStop() { SpeechPlayback.stop() }
            override fun onSkipToNext() { SpeechPlayback.skip(1) }
            override fun onSkipToPrevious() { SpeechPlayback.skip(-1) }
        })
        media.isActive = true
        if (Build.VERSION.SDK_INT >= 26) (getSystemService(NOTIFICATION_SERVICE) as NotificationManager).createNotificationChannel(NotificationChannel("local_reading", getString(R.string.speech_listening), NotificationManager.IMPORTANCE_LOW))
        if (Build.VERSION.SDK_INT >= 33) registerReceiver(noisy, IntentFilter(AudioManager.ACTION_AUDIO_BECOMING_NOISY), RECEIVER_NOT_EXPORTED)
        else { @Suppress("DEPRECATION") registerReceiver(noisy, IntentFilter(AudioManager.ACTION_AUDIO_BECOMING_NOISY)) }
    }
    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        servedSession = SpeechPlayback.serviceSession()
        update(true)
        when (intent?.action) {
            "pause" -> SpeechPlayback.pause()
            "resume" -> SpeechPlayback.beginPlayback()
            "stop" -> SpeechPlayback.stop()
            else -> SpeechPlayback.beginPlayback()
        }
        return START_NOT_STICKY
    }
    fun update(playing: Boolean) {
        media.setPlaybackState(PlaybackState.Builder().setActions(PlaybackState.ACTION_PLAY or PlaybackState.ACTION_PAUSE or PlaybackState.ACTION_STOP or PlaybackState.ACTION_SKIP_TO_NEXT or PlaybackState.ACTION_SKIP_TO_PREVIOUS)
            .setState(if (playing) PlaybackState.STATE_PLAYING else PlaybackState.STATE_PAUSED, PlaybackState.PLAYBACK_POSITION_UNKNOWN, 1f).build())
        val builder = if (Build.VERSION.SDK_INT >= 26) Notification.Builder(this, "local_reading") else { @Suppress("DEPRECATION") Notification.Builder(this) }
        fun action(name: String) = PendingIntent.getService(this, name.hashCode(), Intent(this, SpeechPlaybackService::class.java).setAction(name), PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
        val notification = builder.setContentTitle("Quolivra").setContentText(getString(R.string.speech_listening))
            .setSmallIcon(android.R.drawable.ic_media_play).setVisibility(Notification.VISIBILITY_PRIVATE)
            .setStyle(Notification.MediaStyle().setMediaSession(media.sessionToken).setShowActionsInCompactView(0))
            .addAction(Notification.Action.Builder(if (playing) android.R.drawable.ic_media_pause else android.R.drawable.ic_media_play, getString(if (playing) R.string.speech_pause else R.string.speech_resume), action(if (playing) "pause" else "resume")).build())
            .addAction(Notification.Action.Builder(android.R.drawable.ic_delete, getString(R.string.speech_stop), action("stop")).build())
            .setDeleteIntent(action("stop")).setOngoing(playing).build()
        if (playing) {
            if (Build.VERSION.SDK_INT >= 29) startForeground(8032, notification, ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PLAYBACK)
            else startForeground(8032, notification)
        } else {
            stopForeground(STOP_FOREGROUND_DETACH)
            (getSystemService(NOTIFICATION_SERVICE) as NotificationManager).notify(8032, notification)
        }
    }
    override fun onTaskRemoved(rootIntent: Intent?) { SpeechPlayback.stop(); stopSelf() }
    override fun onDestroy() {
        if (current === this) {
            current = null
            SpeechPlayback.serviceDestroyed(servedSession)
            (getSystemService(NOTIFICATION_SERVICE) as NotificationManager).cancel(8032)
        }
        unregisterReceiver(noisy); media.isActive = false; media.release(); super.onDestroy()
    }
    override fun onBind(intent: Intent?) = null
}
