package com.lamdt.cusage

import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.Context
import android.content.Intent

class UsageWidgetProvider : AppWidgetProvider() {

    override fun onEnabled(context: Context) {
        RefreshWorker.schedulePeriodic(context)
    }

    override fun onDisabled(context: Context) {
        RefreshWorker.cancelPeriodic(context)
    }

    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        // Show cached data immediately, then fetch fresh data in the background.
        WidgetRenderer.renderAll(context)
        RefreshWorker.schedulePeriodic(context)
        // Debounce: WorkManager toggling its own components can re-trigger onUpdate,
        // which would otherwise loop forever.
        val last = UsageRepository(context).cached()?.fetchedAt ?: 0L
        if (System.currentTimeMillis() - last > 60_000) RefreshWorker.refreshNow(context)
    }

    override fun onReceive(context: Context, intent: Intent) {
        super.onReceive(context, intent)
        if (intent.action == ACTION_REFRESH) {
            WidgetRenderer.renderAll(context, refreshing = true)
            RefreshWorker.refreshNow(context)
        }
    }

    companion object {
        const val ACTION_REFRESH = "com.lamdt.cusage.ACTION_REFRESH"
    }
}
