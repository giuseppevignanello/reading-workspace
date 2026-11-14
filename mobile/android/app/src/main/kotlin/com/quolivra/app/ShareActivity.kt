package com.quolivra.app

import android.app.Activity
import android.app.AlertDialog
import android.content.Intent
import android.os.Bundle

/** The Sharesheet targets receipt, independently of the currently open reader. */
class ShareActivity : Activity() {
    private var receiptReady = false
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        receive()
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        receive()
    }

    override fun onPostResume() {
        super.onPostResume()
        // Android may queue a second onNewIntent while this receiver starts.
        // Finish only after those deliveries and the resume callback, never
        // inside onCreate where finishing can discard the queued new intent.
        if (receiptReady) openWorkspace()
    }

    private fun openWorkspace() {
        receiptReady = false
        startActivity(Intent(this, MainActivity::class.java)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
                or Intent.FLAG_ACTIVITY_SINGLE_TOP))
        finish()
    }

    private fun receive() {
        try {
            NativeShareInbox(this).retain(intent)
            receiptReady = true
        } catch (_: Exception) {
            AlertDialog.Builder(this)
                .setMessage(R.string.share_receipt_failed)
                .setPositiveButton(R.string.share_retry) { _, _ ->
                    receive()
                    if (receiptReady) openWorkspace()
                }
                .setNegativeButton(android.R.string.cancel) { _, _ -> finish() }
                .setOnCancelListener { finish() }
                .show()
        }
    }
}
