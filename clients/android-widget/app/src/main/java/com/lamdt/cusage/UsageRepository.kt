package com.lamdt.cusage

import android.content.Context
import java.net.HttpURLConnection
import java.net.URL

data class CachedUsage(
    val accounts: List<AccountUsage>,
    val fetchedAt: Long,
    val lastError: String?,
)

class UsageRepository(private val context: Context) {

    private val prefs = context.applicationContext
        .getSharedPreferences("usage_cache", Context.MODE_PRIVATE)

    /** Fetches from the webhook and stores the raw JSON. Throws on failure. */
    fun refresh(): List<AccountUsage> {
        return try {
            val body = download(Settings(context).url)
            val accounts = UsageParser.parse(body)
            prefs.edit()
                .putString(KEY_JSON, body)
                .putLong(KEY_FETCHED_AT, System.currentTimeMillis())
                .remove(KEY_ERROR)
                .apply()
            accounts
        } catch (e: Exception) {
            prefs.edit().putString(KEY_ERROR, e.message ?: e.javaClass.simpleName).apply()
            throw e
        }
    }

    fun cached(): CachedUsage? {
        val json = prefs.getString(KEY_JSON, null)
        val error = prefs.getString(KEY_ERROR, null)
        if (json == null && error == null) return null
        val accounts = json?.let { runCatching { UsageParser.parse(it) }.getOrNull() }.orEmpty()
        return CachedUsage(accounts, prefs.getLong(KEY_FETCHED_AT, 0L), error)
    }

    private fun download(url: String): String {
        val conn = URL(url).openConnection() as HttpURLConnection
        try {
            conn.connectTimeout = 15_000
            conn.readTimeout = 20_000
            conn.setRequestProperty("Accept", "application/json")
            val code = conn.responseCode
            if (code !in 200..299) throw RuntimeException("HTTP $code")
            return conn.inputStream.bufferedReader().use { it.readText() }
        } finally {
            conn.disconnect()
        }
    }

    private companion object {
        const val KEY_JSON = "json"
        const val KEY_FETCHED_AT = "fetched_at"
        const val KEY_ERROR = "error"
    }
}
