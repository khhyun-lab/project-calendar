package com.example.today_schedule

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.content.Intent
import android.content.Context
import android.content.SharedPreferences
import android.net.Uri
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetProvider

class WidgetProvider4x2 : HomeWidgetProvider() {
    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: SharedPreferences
    ) {
        appWidgetIds.forEach { widgetId ->
            val views = RemoteViews(context.packageName, R.layout.widget_layout_4x2)
            val imagePath = widgetData.getString("filename_widget_4x2", null)
            if (imagePath != null) {
                views.setImageViewUri(R.id.widget_image, Uri.parse(imagePath))
            }
            val open = Intent(Intent.ACTION_VIEW, Uri.parse("aios://calendar"), context, MainActivity::class.java)
            views.setOnClickPendingIntent(
                R.id.widget_image,
                PendingIntent.getActivity(
                    context, 2, open,
                    PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
                )
            )
            appWidgetManager.updateAppWidget(widgetId, views)
        }
    }
}

