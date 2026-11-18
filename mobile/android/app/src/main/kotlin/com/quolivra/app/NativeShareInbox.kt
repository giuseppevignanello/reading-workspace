package com.quolivra.app

import android.content.Context
import android.content.Intent
import android.provider.OpenableColumns
import java.io.File
import java.io.FileOutputStream
import org.json.JSONArray
import org.json.JSONObject
import java.io.IOException
import java.util.UUID

/** Receipt survives an absent Flutter listener and process/activity recreation. */
class NativeShareInbox @JvmOverloads constructor(
    context: Context, preferenceName: String = "native_share_inbox"
) {
    private val context = context.applicationContext
    private val preferences = context.getSharedPreferences(preferenceName, Context.MODE_PRIVATE)

    fun retain(intent: Intent): Boolean {
        if (intent.action == Intent.ACTION_VIEW) {
            val uri = intent.data ?: throw IOException("Missing document URI")
            if (uri.scheme != "content" && uri.scheme != "file") {
                throw IOException("Only local documents are supported")
            }
            var name = uri.lastPathSegment ?: "document"
            if (uri.scheme == "content") {
                context.contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use {
                    if (it.moveToFirst() && !it.isNull(0)) name = it.getString(0)
                }
            }
            name = name.substringAfterLast('/').substringAfterLast('\\')
            val extensions = mapOf("application/pdf" to "pdf", "application/epub+zip" to "epub",
                "application/x-mobipocket-ebook" to "mobi", "application/vnd.amazon.ebook" to "mobi",
                "text/plain" to "txt")
            if (!Regex("(?i).*\\.(pdf|epub|mobi|txt)$").matches(name)) {
                val extension = extensions[intent.type ?: context.contentResolver.getType(uri)]
                    ?: throw IOException("Unsupported local file type")
                name += ".$extension"
            }
            val id = UUID.randomUUID().toString()
            val directory = File(context.filesDir, "open_inbox").apply { mkdirs() }
            val file = File(directory, id)
            try {
                context.contentResolver.openInputStream(uri)?.use { input ->
                    FileOutputStream(file).use { output ->
                        val buffer = ByteArray(64 * 1024)
                        var total = 0L
                        while (true) {
                            val count = input.read(buffer)
                            if (count < 0) break
                            total += count
                            if (total > 100L * 1024 * 1024) throw IOException("Files must be at most 100 MiB.")
                            output.write(buffer, 0, count)
                        }
                        output.fd.sync()
                    }
                } ?: throw IOException("Could not read document")
                synchronized(lock) {
                    val pending = entries()
                    pending.put(JSONObject().put("id", id).put("path", file.absolutePath).put("filename", name))
                    persist(pending)
                }
            } catch (error: Exception) {
                file.delete()
                throw error
            }
            return true
        }
        return synchronized(lock) {
            if (intent.action != Intent.ACTION_SEND && intent.action != Intent.ACTION_SEND_MULTIPLE) {
                return@synchronized false
            }
            ShareLinkIntent.normalize(intent)
            val entries = entries()
            entries.put(JSONObject().put("id", UUID.randomUUID().toString())
                .put("text", intent.getCharSequenceExtra(Intent.EXTRA_TEXT)?.toString() ?: ""))
            persist(entries)
            true
        }
    }

    fun pending(): List<Map<String, String>> = synchronized(lock) {
        val entries = entries()
        (0 until entries.length()).map { index ->
            val entry = entries.getJSONObject(index)
            if (entry.has("path")) mapOf("id" to entry.getString("id"),
                "path" to entry.getString("path"), "filename" to entry.getString("filename"))
            else mapOf("id" to entry.getString("id"), "text" to entry.getString("text"))
        }
    }

    fun acknowledge(id: String) = synchronized(lock) {
        val old = entries()
        val next = JSONArray()
        for (index in 0 until old.length()) {
            val entry = old.getJSONObject(index)
            if (entry.getString("id") != id) next.put(entry)
        }
        persist(next)
        for (index in 0 until old.length()) {
            val entry = old.getJSONObject(index)
            if (entry.getString("id") == id && entry.has("path")) File(entry.getString("path")).delete()
        }
    }

    private fun entries() = JSONArray(preferences.getString("pending", "[]"))

    private fun persist(entries: JSONArray) {
        // apply() is asynchronous: returning before this commit would allow the
        // browser handoff/process death to lose a supposedly received share.
        if (!preferences.edit().putString("pending", entries.toString()).commit()) {
            throw IOException("Could not persist the Android share inbox")
        }
    }

    companion object { private val lock = Any() }
}
