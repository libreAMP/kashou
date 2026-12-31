package com.libreamp.kashou

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.BitmapShader
import android.graphics.Canvas
import android.graphics.Matrix
import android.graphics.Paint
import android.graphics.Shader
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.view.View
import android.widget.RemoteViews
import com.ryanheise.audioservice.AudioServicePlugin
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.concurrent.Executors

class PlayerWidget : AppWidgetProvider() {
    override fun onReceive(context: Context, intent: Intent) {
        val action = intent.action ?: return
        if (!action.startsWith(PRESS)) return super.onReceive(context, intent)
        val pending = goAsync()
        var open = true
        val done = Runnable {
            if (open) pending.finish()
            open = false
        }
        Handler(Looper.getMainLooper()).postDelayed(done, 9000)
        attach(AudioServicePlugin.getFlutterEngine(context), context)
            .invokeMethod(action.removePrefix(PRESS), null, object : MethodChannel.Result {
                override fun success(result: Any?) = done.run()
                override fun error(code: String, message: String?, details: Any?) = done.run()
                override fun notImplemented() = done.run()
            })
    }

    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) = draw(context)

    override fun onAppWidgetOptionsChanged(context: Context, manager: AppWidgetManager, id: Int, options: Bundle) =
        draw(context)

    companion object {
        private const val PRESS = "com.libreamp.kashou.widget."
        private const val ART = 320
        private val worker = Executors.newSingleThreadExecutor()
        private var channel: MethodChannel? = null
        private var engine: FlutterEngine? = null

        fun attach(engine: FlutterEngine, context: Context): MethodChannel {
            channel?.let { if (this.engine === engine) return it }
            val app = context.applicationContext
            val fresh = MethodChannel(engine.dartExecutor.binaryMessenger, "com.libreamp.kashou/widget")
            fresh.setMethodCallHandler { call, result ->
                val song = call.arguments as Map<*, *>
                worker.execute { save(app, song) }
                draw(app)
                result.success(null)
            }
            this.engine = engine
            channel = fresh
            return fresh
        }

        private fun artFile(context: Context) = File(context.filesDir, "widget_art")

        private fun save(context: Context, song: Map<*, *>) {
            context.getSharedPreferences("widget", 0).edit()
                .putString("title", song["title"] as String?)
                .putString("artist", song["artist"] as String?)
                .putBoolean("playing", song["playing"] == true)
                .commit()
            if (!song.containsKey("art")) return
            val art = song["art"] as ByteArray?
            if (art == null) artFile(context).delete() else artFile(context).writeBytes(art)
        }

        private fun draw(context: Context) = worker.execute {
            val manager = AppWidgetManager.getInstance(context) ?: return@execute
            val ids = manager.getAppWidgetIds(ComponentName(context, PlayerWidget::class.java))
            if (ids.isEmpty()) return@execute
            val art = cover(artFile(context))
            for (id in ids) manager.updateAppWidget(id, views(context, art, manager.getAppWidgetOptions(id)))
        }

        private fun views(context: Context, art: Bitmap?, size: Bundle): RemoteViews {
            val state = context.getSharedPreferences("widget", 0)
            val title = state.getString("title", null)
            val playing = channel != null && state.getBoolean("playing", false)
            val tall = size.getInt(AppWidgetManager.OPTION_APPWIDGET_MAX_HEIGHT) >= 130
            val wide = tall || size.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH, 300) >= 240
            return RemoteViews(context.packageName, if (tall) R.layout.widget_player_tall else R.layout.widget_player).apply {
                setTextViewText(R.id.title, title ?: "Kashou")
                setTextViewText(R.id.artist, state.getString("artist", null) ?: context.getString(R.string.widget_empty))
                if (art == null) setImageViewResource(R.id.art, R.mipmap.ic_launcher) else setImageViewBitmap(R.id.art, art)
                setImageViewResource(R.id.play, if (playing) R.drawable.widget_pause else R.drawable.widget_play)
                setInt(R.id.play, "setBackgroundResource", if (playing) R.drawable.widget_square else R.drawable.widget_round)
                setContentDescription(R.id.play, context.getString(if (playing) R.string.widget_pause else R.string.widget_play))
                for ((view, name) in listOf(R.id.play to "toggle", R.id.next to "next", R.id.previous to "previous")) {
                    setOnClickPendingIntent(view, press(context, name))
                }
                setViewVisibility(R.id.next, if (wide) View.VISIBLE else View.GONE)
                setViewVisibility(R.id.previous, if (wide) View.VISIBLE else View.GONE)
                val app = Intent(context, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                setOnClickPendingIntent(R.id.widget, PendingIntent.getActivity(context, 0, app, PendingIntent.FLAG_IMMUTABLE))
            }
        }

        private fun press(context: Context, name: String) = PendingIntent.getBroadcast(
            context, 0, Intent(context, PlayerWidget::class.java).setAction(PRESS + name)
                .addFlags(Intent.FLAG_RECEIVER_FOREGROUND), PendingIntent.FLAG_IMMUTABLE)

        private fun cover(file: File): Bitmap? {
            val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
            BitmapFactory.decodeFile(file.path, bounds)
            val short = minOf(bounds.outWidth, bounds.outHeight)
            if (short <= 0) return null
            val source = BitmapFactory.decodeFile(file.path, BitmapFactory.Options().apply {
                inSampleSize = Integer.highestOneBit(maxOf(1, short / ART))
            }) ?: return null
            val scale = ART.toFloat() / minOf(source.width, source.height)
            val shader = BitmapShader(source, Shader.TileMode.CLAMP, Shader.TileMode.CLAMP)
            shader.setLocalMatrix(Matrix().apply {
                setScale(scale, scale)
                postTranslate((ART - source.width * scale) / 2, (ART - source.height * scale) / 2)
            })
            val paint = Paint(Paint.ANTI_ALIAS_FLAG or Paint.FILTER_BITMAP_FLAG).apply { this.shader = shader }
            return Bitmap.createBitmap(ART, ART, Bitmap.Config.ARGB_8888).also {
                Canvas(it).drawRoundRect(0f, 0f, ART.toFloat(), ART.toFloat(), ART / 4f, ART / 4f, paint)
            }
        }
    }
}
