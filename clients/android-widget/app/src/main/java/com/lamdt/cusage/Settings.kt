package com.lamdt.cusage

import android.content.Context
import android.graphics.Color

/** User-editable settings, stored in SharedPreferences. */
class Settings(context: Context) {
    private val prefs = context.applicationContext
        .getSharedPreferences("settings", Context.MODE_PRIVATE)

    var url: String
        get() = prefs.getString(KEY_URL, null)?.takeIf { it.isNotBlank() } ?: BuildConfig.USAGE_URL
        set(v) = prefs.edit().putString(KEY_URL, v.trim()).apply()

    /** Base text colour as "#RRGGBB"/"#AARRGGBB", or "" = follow theme. */
    var textColorHex: String
        get() = prefs.getString(KEY_COLOR, "") ?: ""
        set(v) = prefs.edit().putString(KEY_COLOR, v.trim()).apply()

    /** Data older than this is flagged with (!). */
    var staleMinutes: Int
        get() = prefs.getInt(KEY_STALE, 30)
        set(v) = prefs.edit().putInt(KEY_STALE, v.coerceIn(1, 24 * 60)).apply()

    fun textColor(context: Context): Int =
        parseColor(textColorHex) ?: context.getColor(R.color.text_primary)

    companion object {
        private const val KEY_URL = "url"
        private const val KEY_COLOR = "text_color"
        private const val KEY_STALE = "stale_minutes"

        fun parseColor(hex: String): Int? =
            if (hex.isBlank()) null else runCatching { Color.parseColor(hex.trim()) }.getOrNull()

        fun isValidUrl(u: String): Boolean =
            u.trim().let { (it.startsWith("https://") || it.startsWith("http://")) && it.length > 10 }
    }
}
