package com.readingworkspace.mobile

import android.content.Intent
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterActivity() {
    private var speech: LocalSpeech? = null
    private var documentExport: DocumentExportSaver? = null
    override fun onCreate(savedInstanceState: Bundle?) {
        ShareLinkIntent.normalize(intent)
        super.onCreate(savedInstanceState)
    }
    override fun onNewIntent(intent: Intent) {
        ShareLinkIntent.normalize(intent)
        super.onNewIntent(intent)
        setIntent(intent)
    }
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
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
    override fun onDestroy() { documentExport?.close(); documentExport = null; speech?.close(); speech = null; super.onDestroy() }
}
