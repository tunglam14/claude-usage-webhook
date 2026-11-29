package com.lamdt.cusage

import android.content.Context
import java.time.Duration
import java.time.Instant

/** One profile row, split into columns: name - pct5 / reset5 - pct7 / reset7 (!) */
data class RowModel(
    val name: String,
    val pct5: String, val pct5Color: Int?, val reset5: String,
    val pct7: String, val pct7Color: Int?, val reset7: String,
    val outdated: Boolean,
)

object RowFormatter {

    fun build(
        context: Context,
        a: AccountUsage,
        cache: CachedUsage,
        settings: Settings,
        now: Instant = Instant.now(),
    ) = RowModel(
        name = a.displayName,
        pct5 = a.fiveHour?.let { "${it.pct}%" } ?: "–",
        pct5Color = a.fiveHour?.let { Format.pctColor(context, it.pct) },
        reset5 = Format.resetHours(a.fiveHour?.resetsAt, now),
        pct7 = a.sevenDay?.let { "${it.pct}%" } ?: "–",
        pct7Color = a.sevenDay?.let { Format.pctColor(context, it.pct) },
        reset7 = Format.resetDays(a.sevenDay?.resetsAt, now),
        outdated = isOutdated(a, cache, settings, now),
    )

    /** Column view ids that take the user's base text colour. */
    val baseColorIds = intArrayOf(
        R.id.name, R.id.sep1, R.id.sep2, R.id.reset5, R.id.sep3, R.id.sep4, R.id.reset7,
    )

    /**
     * Outdated when: the source flags it (stale / status != ok / error), the entry's own
     * timestamp is older than the threshold, our last successful fetch is older than the
     * threshold, or a reset time has already passed (so the % shown is no longer valid).
     */
    fun isOutdated(a: AccountUsage, cache: CachedUsage, settings: Settings, now: Instant): Boolean {
        val maxAge = Duration.ofMinutes(settings.staleMinutes.toLong())
        fun old(t: Instant?) = t == null || Duration.between(t, now) > maxAge
        return !a.isOk ||
            a.error != null ||
            old(a.ts) ||
            old(Instant.ofEpochMilli(cache.fetchedAt)) ||
            a.fiveHour?.resetsAt?.isBefore(now) == true ||
            a.sevenDay?.resetsAt?.isBefore(now) == true
    }
}
