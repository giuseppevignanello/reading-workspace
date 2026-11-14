package com.quolivra.app

import android.content.Context
import android.content.Intent
import org.json.JSONArray
import org.json.JSONObject
import java.io.IOException
import java.util.UUID

/** Receipt survives an absent Flutter listener and process/activity recreation. */
class NativeShareInbox @JvmOverloads constructor(
    context: Context, preferenceName: String = "native_share_inbox"
) {
    private val preferences = context.getSharedPreferences(preferenceName, Context.MODE_PRIVATE)

    fun retain(intent: Intent): Boolean = synchronized(lock) {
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

    fun pending(): List<Map<String, String>> = synchronized(lock) {
        val entries = entries()
        (0 until entries.length()).map { index ->
            val entry = entries.getJSONObject(index)
            mapOf("id" to entry.getString("id"), "text" to entry.getString("text"))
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
