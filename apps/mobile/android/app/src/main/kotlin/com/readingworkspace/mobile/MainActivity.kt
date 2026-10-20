package com.readingworkspace.mobile

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterActivity() {
    private var speech: LocalSpeech? = null
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        speech = LocalSpeech(this, flutterEngine.dartExecutor.binaryMessenger)
    }
    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        if (speech?.permissionResult(requestCode, grantResults) != true) super.onRequestPermissionsResult(requestCode, permissions, grantResults)
    }
    // onStop avoids cancelling the just-in-time permission dialog in onPause.
    override fun onStop() { speech?.cancelDictation(true); super.onStop() }
    override fun onDestroy() { speech?.close(); speech = null; super.onDestroy() }
}
