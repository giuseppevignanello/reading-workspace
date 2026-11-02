package com.readingworkspace.mobile

import android.app.Activity
import android.content.Intent
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.io.IOException

/** The picker owns the name; write to its returned URI without a second rename. */
class DocumentExportSaver(private val activity: Activity, messenger: BinaryMessenger) {
    private val channel = MethodChannel(messenger, "reading_workspace/document_export")
    private var pending: MethodChannel.Result? = null
    private var content: ByteArray? = null
    private var writing = false

    init {
        channel.setMethodCallHandler { call, result ->
            if (call.method != "save") {
                result.notImplemented()
            } else if (pending != null) {
                result.error("export_busy", "Another export is still open", null)
            } else {
                val bytes = call.argument<ByteArray>("bytes")
                val name = call.argument<String>("fileName")
                val mime = call.argument<String>("mimeType")
                if (bytes == null || bytes.isEmpty() || name.isNullOrBlank() || mime.isNullOrBlank()) {
                    result.error("invalid_export", "Missing document content or filename", null)
                } else {
                    pending = result
                    content = bytes
                    try {
                        activity.startActivityForResult(
                            Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                                addCategory(Intent.CATEGORY_OPENABLE)
                                type = mime
                                putExtra(Intent.EXTRA_TITLE, name)
                            }, REQUEST_CODE
                        )
                    } catch (error: Exception) {
                        fail(error)
                    }
                }
            }
        }
    }

    fun activityResult(requestCode: Int, resultCode: Int, data: Intent?): Boolean {
        if (requestCode != REQUEST_CODE) return false
        if (pending == null) return true
        if (writing) return true
        if (resultCode != Activity.RESULT_OK) {
            pending?.success(null)
            clear()
            return true
        }
        val uri = data?.data
        val bytes = content
        if (uri == null || bytes == null || bytes.isEmpty()) {
            fail(IOException("The save destination or document content is unavailable"))
            return true
        }
        // Retain the complete content across picker/keyboard/background events.
        // Opening in wt mode also truncates a previously longer destination.
        writing = true
        Thread {
            try {
                ExportContent.save(bytes, object : ExportContent.Destination {
                    override fun openOutput() = activity.contentResolver.openOutputStream(uri, "wt")
                    override fun openInput() = activity.contentResolver.openInputStream(uri)
                })
                activity.runOnUiThread {
                    pending?.success(uri.toString())
                    clear()
                }
            } catch (error: Exception) {
                activity.runOnUiThread { fail(error) }
            }
        }.start()
        return true
    }

    private fun clear() { pending = null; content = null; writing = false }
    private fun fail(error: Exception) {
        pending?.error("export_failed", error.message ?: "Cannot save document", null)
        clear()
    }

    fun close() {
        channel.setMethodCallHandler(null)
        if (pending != null) fail(IOException("Export interrupted; please retry"))
    }

    companion object { private const val REQUEST_CODE = 62817 }
}
