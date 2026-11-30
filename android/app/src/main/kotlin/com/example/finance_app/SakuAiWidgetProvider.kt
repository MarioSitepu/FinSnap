package com.example.finance_app

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.net.Uri
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetProvider

class SakuAiWidgetProvider : HomeWidgetProvider() {
    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: SharedPreferences,
    ) {
        val dailySafe = widgetData.getString("daily_safe_to_spend", "Rp 0") ?: "Rp 0"
        val operational = widgetData.getString("operational_balance", "Rp 0") ?: "Rp 0"

        for (appWidgetId in appWidgetIds) {
            val views = RemoteViews(context.packageName, R.layout.sakuai_widget_4x2).apply {
                setTextViewText(R.id.tv_daily_safe, dailySafe)
                setTextViewText(R.id.tv_operational_balance, "Saldo: $operational")

                setOnClickPendingIntent(
                    R.id.btn_quick_manual,
                    buildDeepLinkPendingIntent(context, "sakuai://quick-add?mode=manual", 101),
                )
                setOnClickPendingIntent(
                    R.id.btn_quick_ai,
                    buildDeepLinkPendingIntent(context, "sakuai://quick-add?mode=ai", 102),
                )
                setOnClickPendingIntent(
                    R.id.btn_quick_ocr,
                    buildDeepLinkPendingIntent(context, "sakuai://quick-add?mode=ocr", 103),
                )
            }
            appWidgetManager.updateAppWidget(appWidgetId, views)
        }
    }

    private fun buildDeepLinkPendingIntent(
        context: Context,
        uriString: String,
        requestCode: Int,
    ): PendingIntent {
        val intent = Intent(Intent.ACTION_VIEW, Uri.parse(uriString), context, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
        }
        return PendingIntent.getActivity(
            context,
            requestCode,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    }
}
