package com.quolivra.app

import android.app.Activity
import android.app.AlertDialog
import android.content.Intent
import android.os.Bundle
import java.util.concurrent.Executors

/** Persist provider data off the UI thread before opening the workspace. */
class ShareActivity : Activity() {
    private val receiptWorker = Executors.newSingleThreadExecutor()
    private var pending = 0
    private var receiptReady = false
    private var resumed = false
    private var failed = false

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        receive(Intent(intent))
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        receive(Intent(intent))
    }

    override fun onPostResume() {
        super.onPostResume()
        resumed = true
        openIfReady()
    }

    override fun onPause() {
        resumed = false
        super.onPause()
    }

    private fun openIfReady() {
        if (!resumed || pending != 0 || !receiptReady || failed || isFinishing) return
        receiptReady = false
        startActivity(Intent(this, MainActivity::class.java)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
                or Intent.FLAG_ACTIVITY_SINGLE_TOP))
        finish()
    }

    private fun receive(delivery: Intent) {
        pending++
        receiptWorker.execute {
            val error = try {
                NativeShareInbox(this).retain(delivery)
                null
            } catch (failure: Exception) { failure }
            runOnUiThread {
                pending--
                if (isDestroyed || isFinishing) return@runOnUiThread
                if (error == null) {
                    receiptReady = true
                    openIfReady()
                } else {
                    failed = true
                    AlertDialog.Builder(this)
                        .setMessage(if (delivery.action == Intent.ACTION_VIEW) error.message
                            else getString(R.string.share_receipt_failed))
                        .setPositiveButton(R.string.share_retry) { _, _ ->
                            failed = false
                            receive(delivery)
                        }
                        .setNegativeButton(android.R.string.cancel) { _, _ -> finish() }
                        .setOnCancelListener { finish() }
                        .show()
                }
            }
        }
    }

    override fun onDestroy() {
        // Already scheduled receipts finish durably even if the activity closes.
        receiptWorker.shutdown()
        super.onDestroy()
    }
}
