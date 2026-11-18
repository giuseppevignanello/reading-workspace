package com.quolivra.app

import android.content.Intent
import android.app.ActivityManager
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var speech: LocalSpeech? = null
    private var documentExport: DocumentExportSaver? = null
    private var shareChannel: MethodChannel? = null
    private var translationResources: MethodChannel? = null
    private fun retainShare(intent: Intent) {
        // Also handle previously cached/direct MainActivity share targets.
        if (NativeShareInbox(this).retain(intent)) {
            intent.action = Intent.ACTION_MAIN
            intent.removeExtra(Intent.EXTRA_TEXT)
            intent.removeExtra(Intent.EXTRA_STREAM)
            intent.clipData = null
            intent.setDataAndType(null, null)
        }
    }
    override fun onCreate(savedInstanceState: Bundle?) {
        retainShare(intent)
        super.onCreate(savedInstanceState)
    }
    override fun onNewIntent(intent: Intent) {
        retainShare(intent)
        super.onNewIntent(intent)
        setIntent(intent)
        shareChannel?.invokeMethod("changed", null)
    }
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        translationResources = MethodChannel(flutterEngine.dartExecutor.binaryMessenger,
            "com.quolivra.app/translation_resources").also { channel ->
            channel.setMethodCallHandler { call, result ->
                if (call.method == "lowMemory") {
                    val info = ActivityManager.MemoryInfo()
                    (getSystemService(ACTIVITY_SERVICE) as ActivityManager).getMemoryInfo(info)
                    // Headroom for native weights, decoder and Flutter; not a peak-RSS guarantee.
                    result.success(info.lowMemory || info.availMem < maxOf(info.threshold, 384L * 1024 * 1024))
                } else result.notImplemented()
            }
        }
        shareChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger,
            "com.quolivra.app/share_inbox").also { channel ->
            channel.setMethodCallHandler { call, result ->
                try {
                    val inbox = NativeShareInbox(this)
                    when (call.method) {
                        "pending" -> result.success(inbox.pending())
                        "acknowledge" -> {
                            val id = call.argument<String>("id")
                                ?: throw IllegalArgumentException("Missing share receipt id")
                            inbox.acknowledge(id)
                            result.success(null)
                        }
                        else -> result.notImplemented()
                    }
                } catch (error: Exception) {
                    result.error("share_inbox", error.message, null)
                }
            }
        }
        speech = LocalSpeech(this, flutterEngine.dartExecutor.binaryMessenger)
        documentExport = DocumentExportSaver(this, flutterEngine.dartExecutor.binaryMessenger)
    }
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (documentExport?.activityResult(requestCode, resultCode, data) != true) super.onActivityResult(requestCode, resultCode, data)
    }
    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        if (speech?.permissionResult(requestCode, grantResults) != true) super.onRequestPermissionsResult(requestCode, permissions, grantResults)
    }
    override fun onStart() { super.onStart(); speech?.foregrounded() }
    override fun onStop() { speech?.backgrounded(); super.onStop() }
    override fun onDestroy() { translationResources?.setMethodCallHandler(null); translationResources = null; shareChannel?.setMethodCallHandler(null); shareChannel = null; documentExport?.close(); documentExport = null; speech?.close(); speech = null; super.onDestroy() }
}
