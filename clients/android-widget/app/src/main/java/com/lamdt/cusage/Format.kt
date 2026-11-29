package com.lamdt.cusage

import android.content.Context
import java.time.Duration
import java.time.Instant
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.util.Locale

object Format {
    private val hhmm = DateTimeFormatter.ofPattern("HH:mm")

    /** Session reset: "3h38", "0h05". */
    fun resetHours(at: Instant?, now: Instant = Instant.now()): String {
        if (at == null) return "–"
        val d = Duration.between(now, at)
        if (d.isNegative) return "0h00"
        return "${d.toHours()}h%02d".format(d.toMinutes() % 60)
    }

    /** Weekly reset in days with one decimal: "0.5d", "4.4d". */
    fun resetDays(at: Instant?, now: Instant = Instant.now()): String {
        if (at == null) return "–"
        val d = Duration.between(now, at)
        if (d.isNegative) return "0d"
        return String.format(Locale.US, "%.1fd", d.toMinutes() / 1440.0)
    }

    fun time(epochMillis: Long): String =
        Instant.ofEpochMilli(epochMillis).atZone(ZoneId.systemDefault()).format(hhmm)

    /** Colour for a usage percentage. */
    fun pctColor(context: Context, pct: Int): Int = context.getColor(
        when {
            pct >= 90 -> R.color.usage_high
            pct >= 70 -> R.color.usage_mid
            else -> R.color.usage_low
        }
    )
}
