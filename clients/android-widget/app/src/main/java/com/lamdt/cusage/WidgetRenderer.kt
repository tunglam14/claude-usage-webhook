package com.lamdt.cusage

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.view.View
import android.widget.RemoteViews
import java.time.Instant

object WidgetRenderer {

    fun renderAll(context: Context, refreshing: Boolean = false) {
        val manager = AppWidgetManager.getInstance(context)
        val ids = manager.getAppWidgetIds(ComponentName(context, UsageWidgetProvider::class.java))
        if (ids.isEmpty()) return
        val views = build(context, UsageRepository(context).cached(), refreshing)
        manager.updateAppWidget(ids, views)
    }

    private fun build(context: Context, cache: CachedUsage?, refreshing: Boolean): RemoteViews {
        val settings = Settings(context)
        val textColor = settings.textColor(context)
        val now = Instant.now()

        val root = RemoteViews(context.packageName, R.layout.widget_usage)
        root.removeAllViews(R.id.rows)
        root.setTextColor(R.id.empty, textColor)

        val accounts = cache?.accounts.orEmpty()
        if (cache == null || accounts.isEmpty()) {
            root.setViewVisibility(R.id.empty, View.VISIBLE)
            root.setTextViewText(
                R.id.empty,
                when {
                    refreshing -> "Đang tải dữ liệu…"
                    cache?.lastError != null -> "(!) Lỗi: ${cache.lastError}\nChạm để thử lại"
                    else -> "Đang tải dữ liệu…"
                }
            )
        } else {
            root.setViewVisibility(R.id.empty, View.GONE)
            accounts.forEach { a ->
                root.addView(R.id.rows, bindRow(context, RowFormatter.build(context, a, cache, settings, now), textColor))
            }
        }

        // No header row: tapping anywhere refreshes. Outdated/failed data shows (!) per row.
        val refresh = refreshIntent(context)
        root.setOnClickPendingIntent(android.R.id.background, refresh)
        root.setOnClickPendingIntent(R.id.rows, refresh)
        root.setOnClickPendingIntent(R.id.empty, refresh)
        return root
    }


    private fun bindRow(context: Context, m: RowModel, textColor: Int): RemoteViews {
        val row = RemoteViews(context.packageName, R.layout.widget_row)
        RowFormatter.baseColorIds.forEach { row.setTextColor(it, textColor) }
        row.setTextViewText(R.id.name, m.name)
        row.setTextViewText(R.id.pct5, m.pct5)
        row.setTextColor(R.id.pct5, m.pct5Color ?: textColor)
        row.setTextViewText(R.id.reset5, m.reset5)
        row.setTextViewText(R.id.pct7, m.pct7)
        row.setTextColor(R.id.pct7, m.pct7Color ?: textColor)
        row.setTextViewText(R.id.reset7, m.reset7)
        row.setViewVisibility(R.id.warn, if (m.outdated) View.VISIBLE else View.INVISIBLE)
        return row
    }

    private fun refreshIntent(context: Context): PendingIntent {
        val intent = Intent(context, UsageWidgetProvider::class.java)
            .setAction(UsageWidgetProvider.ACTION_REFRESH)
        return PendingIntent.getBroadcast(
            context, 0, intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
    }

}
