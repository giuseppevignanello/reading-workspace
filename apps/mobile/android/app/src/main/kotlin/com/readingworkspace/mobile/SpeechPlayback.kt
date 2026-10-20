package com.readingworkspace.mobile

import android.app.*
import android.content.*
import android.content.pm.ServiceInfo
import android.media.*
import android.media.session.MediaSession
import android.media.session.PlaybackState
import android.os.*
import android.speech.tts.TextToSpeech
import android.speech.tts.UtteranceProgressListener
import java.util.Locale

/** Owns direct OS playback, including sentence progression while Flutter is idle. */
object SpeechPlayback {
    private lateinit var context: Context
    private val main = Handler(Looper.getMainLooper())
    private var engine: TextToSpeech? = null
    private var initialized: Boolean? = null
    private val engines = linkedMapOf<String, TextToSpeech>()
    private val labels = mutableMapOf<String, String>()
    private val waiting = mutableListOf<(Boolean) -> Unit>()
    var emit: ((Map<String, Any?>) -> Unit)? = null
    private var session: String? = null
    private var chunks = emptyList<String>()
    private var index = 0
    private var generation = 0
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
            engines.clear(); labels.clear(); engine = null; initialized = null
        }
        initialized?.let { callback(it); return }
        waiting.add(callback)
        if (engine != null) return
        engine = TextToSpeech(context) { status -> main.post {
            val default = engine!!
            val available = default.engines
            val names = available.map { it.name }.distinct()
            available.forEach { labels[it.name] = it.label }
            if (status == TextToSpeech.SUCCESS) {
                engines[default.defaultEngine ?: "default"] = default
                observe(default)
            }
            fun complete() {
                initialized = engines.isNotEmpty()
                val callbacks = waiting.toList(); waiting.clear()
                callbacks.forEach { it(initialized == true) }
            }
            val others = names.filter { it !in engines }
            fun load(index: Int) {
                if (index == others.size) { complete(); return }
                val name = others[index]
                var candidate: TextToSpeech? = null
                candidate = TextToSpeech(context, { code -> main.post {
                    if (code == TextToSpeech.SUCCESS) {
                        engines[name] = candidate!!; observe(candidate!!)
                    } else candidate?.shutdown()
                    load(index + 1)
                } }, name)
            }
            load(0)
        } }
    }
    private fun observe(tts: TextToSpeech) {
        tts.setOnUtteranceProgressListener(object : UtteranceProgressListener() {
            override fun onStart(id: String?) { main.post { if (id == utteranceId()) event("playing") } }
            override fun onDone(id: String?) { main.post {
                if (id != utteranceId() || paused || session == null) return@post
                if (index + 1 < chunks.size) { index++; speak() }
                else { event("completed"); stopInternal() }
            } }
            @Deprecated("Deprecated in Java")
            override fun onError(id: String?) { main.post { if (id == utteranceId()) { event("error"); stopInternal() } } }
        })
    }
    fun voices(locale: String): List<Map<String, String>> = engines.flatMap { (name, tts) ->
        tts.voices.orEmpty()
            .filter { !it.isNetworkConnectionRequired && SpeechLocales.voiceRank(locale, SpeechLocales.canonical(it.locale)) >= 0 && !it.features.orEmpty().contains(TextToSpeech.Engine.KEY_FEATURE_NOT_INSTALLED) }
            .map { mapOf("id" to "$name::${it.name}", "name" to "${labels[name] ?: name} · ${it.name}", "locale" to SpeechLocales.canonical(it.locale)) }
    }.sortedWith(compareBy({ SpeechLocales.voiceRank(locale, it["locale"]!!) }, { it["name"] }))
    fun listen(args: Map<*, *>) {
        stop()
        val voiceId = args["voice"] as String
        val locale = args["locale"] as String
        require(voices(locale).any { it["id"] == voiceId })
        val engineName = voiceId.substringBefore("::")
        val nativeVoice = voiceId.substringAfter("::")
        engine = engines[engineName] ?: throw IllegalArgumentException()
        val voice = engine!!.voices.first { it.name == nativeVoice }
        require(engine!!.setVoice(voice) == TextToSpeech.SUCCESS)
        engine!!.setAudioAttributes(AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_MEDIA).setContentType(AudioAttributes.CONTENT_TYPE_SPEECH).build())
        engine!!.setSpeechRate((args["rate"] as Number).toFloat().coerceIn(.75f, 2f))
        chunks = (args["chunks"] as List<*>).map { it as String }
        require(chunks.isNotEmpty() && chunks.all { it.isNotBlank() && it.length < TextToSpeech.getMaxSpeechInputLength() })
        index = (args["index"] as Number).toInt().coerceIn(chunks.indices)
        session = args["session"] as String; paused = false
        // Start only from an explicit foreground user action.
        val intent = Intent(context, SpeechPlaybackService::class.java)
        if (Build.VERSION.SDK_INT >= 26) context.startForegroundService(intent) else context.startService(intent)
        val minutes = (args["sleepMinutes"] as? Number)?.toLong() ?: 0
        if (minutes > 0) { timer = Runnable { stop() }; main.postDelayed(timer!!, minutes.coerceAtMost(60) * 60_000) }
    }
    private fun utteranceId() = "$session:$index:$generation"
    private fun speak() {
        if (session == null || paused) return
        generation++
        // Only actual user-started playback holds a bounded CPU wake lock.
        // Refresh at sentence boundaries so the next utterance can start while
        // the display is off; never hold this lock during dictation or pause.
        if (playbackWakeLock == null) {
            playbackWakeLock = (context.getSystemService(Context.POWER_SERVICE) as PowerManager)
                .newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "ReadingWorkspace:LocalSpeech")
                .apply { setReferenceCounted(false) }
        }
        playbackWakeLock?.acquire(10 * 60_000L)
        if (engine?.speak(chunks[index], TextToSpeech.QUEUE_FLUSH, null, utteranceId()) != TextToSpeech.SUCCESS) { event("error"); stopInternal() }
    }
    fun pause(expected: String? = null) {
        if (expected != null && expected != session) return
        if (session == null || paused) return
        paused = true; generation++; engine?.stop(); releaseWakeLock(); abandonFocus(); event("paused")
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
    fun serviceDestroyed(expected: String?) {
        if (expected != null && expected == session) pause()
    }
    fun beginPlayback() {
        if (session == null) return
        if (!takeFocus()) { event("error"); stop(); return }
        paused = false; speak() // Resume restarts the current sentence.
    }
    fun skip(delta: Int) {
        if (session == null) return
        index = (index + delta).coerceIn(chunks.indices)
        if (paused) event("paused") else speak()
    }
    fun stop(expected: String? = null) {
        if (expected != null && expected != session) return
        if (session != null) event("stopped")
        stopInternal()
    }
    private fun stopInternal() {
        generation++; engine?.stop(); releaseWakeLock(); abandonFocus()
        timer?.let { main.removeCallbacks(it) }; timer = null
        session = null; chunks = emptyList(); paused = false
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
    private fun event(type: String) {
        emit?.invoke(mapOf("type" to type, "session" to session, "index" to index))
        SpeechPlaybackService.current?.update(type == "playing")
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
        media = MediaSession(this, "Reading Workspace")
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
        val notification = builder.setContentTitle("Reading Workspace").setContentText(getString(R.string.speech_listening))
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
