package com.lamdt.cusage

import org.json.JSONArray
import org.json.JSONObject
import org.json.JSONTokener
import java.time.Instant
import java.time.OffsetDateTime

data class UsageLimit(val pct: Int, val resetsAt: Instant?)

data class AccountUsage(
    val profile: String,
    val email: String?,
    val org: String?,
    val plan: String?,
    val status: String,
    val error: String?,
    val stale: Boolean,
    val fiveHour: UsageLimit?,
    val sevenDay: UsageLimit?,
    val ts: Instant?,
) {
    /** "claude-vccorp" -> "vccorp" */
    val displayName: String
        get() = profile.removePrefix("claude-").ifBlank { org ?: email ?: "?" }

    val isOk: Boolean get() = status == "ok" && !stale
}

object UsageParser {

    /**
     * Accepts any of:
     *  [ { "data": [ entry, ... ] } ]   (current n8n output)
     *  { "data": [ entry, ... ] }
     *  [ entry, ... ]
     */
    fun parse(json: String): List<AccountUsage> {
        val out = mutableListOf<AccountUsage>()
        walk(JSONTokener(json).nextValue(), out)
        return out
    }

    private fun walk(node: Any?, out: MutableList<AccountUsage>) {
        when (node) {
            is JSONArray -> for (i in 0 until node.length()) walk(node.opt(i), out)
            is JSONObject -> {
                val data = node.opt("data")
                if (data is JSONArray) walk(data, out)
                else if (node.has("five_hour") || node.has("limits") || node.has("profile")) {
                    out += parseEntry(node)
                }
            }
        }
    }

    private fun parseEntry(o: JSONObject): AccountUsage {
        val account = o.optJSONObject("account")
        val limits = o.optJSONArray("limits")
        return AccountUsage(
            profile = o.optStringOrNull("profile") ?: o.optStringOrNull("host") ?: "claude",
            email = account?.optStringOrNull("email"),
            org = account?.optStringOrNull("org"),
            plan = o.optStringOrNull("plan"),
            status = o.optStringOrNull("status") ?: "unknown",
            error = o.optStringOrNull("error"),
            stale = o.optBoolean("stale", false),
            fiveHour = parseLimit(o.optJSONObject("five_hour"), "pct")
                ?: findLimit(limits, "session"),
            sevenDay = parseLimit(o.optJSONObject("seven_day"), "pct")
                ?: findLimit(limits, "weekly_all"),
            ts = parseInstant(o.optStringOrNull("ts")),
        )
    }

    private fun findLimit(limits: JSONArray?, kind: String): UsageLimit? {
        if (limits == null) return null
        for (i in 0 until limits.length()) {
            val l = limits.optJSONObject(i) ?: continue
            if (l.optString("kind") == kind) return parseLimit(l, "percent")
        }
        return null
    }

    private fun parseLimit(o: JSONObject?, pctKey: String): UsageLimit? {
        if (o == null || o.isNull(pctKey)) return null
        return UsageLimit(
            pct = o.optDouble(pctKey, 0.0).toInt().coerceIn(0, 100),
            resetsAt = parseInstant(o.optStringOrNull("resets_at")),
        )
    }

    private fun parseInstant(s: String?): Instant? = s?.let {
        runCatching { OffsetDateTime.parse(it).toInstant() }
            .recoverCatching { _ -> Instant.parse(it) }
            .getOrNull()
    }

    private fun JSONObject.optStringOrNull(key: String): String? =
        if (isNull(key)) null else optString(key).takeIf { it.isNotEmpty() }
}
