package com.jash.pocket

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Color
import android.os.Handler
import android.os.Looper
import android.util.Log
import com.yausername.ffmpeg.FFmpeg
import com.yausername.youtubedl_android.YoutubeDL
import com.yausername.youtubedl_android.YoutubeDLRequest
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.concurrent.Executors

/**
 * The only Android-specific part of adding a song: runs yt-dlp on the phone.
 * Dart sees two channels, so another platform can supply its own version.
 */
class Converter private constructor(private val context: Context, messenger: BinaryMessenger) {
    companion object {
        private var attachedTo: BinaryMessenger? = null

        /** The engine can outlive the screen, so only connect to each one once. */
        fun attach(context: Context, messenger: BinaryMessenger) {
            if (attachedTo === messenger) return
            attachedTo = messenger
            Converter(context, messenger)
        }
    }

    private val main = Handler(Looper.getMainLooper())
    // One at a time: conversions are heavy, and an update must not swap yt-dlp mid-run.
    private val worker = Executors.newSingleThreadExecutor()
    private var events: EventChannel.EventSink? = null
    private var ready = false

    init {
        MethodChannel(messenger, "pocket/converter").setMethodCallHandler { call, result ->
            when (call.method) {
                "convert" -> run(result) {
                    convert(
                        call.argument<String>("id")!!,
                        call.argument<String>("url")!!,
                        call.argument<String>("dir")!!,
                        call.argument<String>("format")!!,
                    )
                }
                "cancel" -> {
                    // Off the worker thread, which is busy with the job being cancelled.
                    val id = call.argument<String>("id")!!
                    Thread { YoutubeDL.destroyProcessById(id) }.start()
                    result.success(null)
                }
                "version" -> run(result) { prepare(); YoutubeDL.versionName(context) }
                "update" -> run(result) {
                    prepare()
                    YoutubeDL.updateYoutubeDL(context, YoutubeDL.UpdateChannel.STABLE)?.name
                }
                else -> result.notImplemented()
            }
        }
        EventChannel(messenger, "pocket/converter/progress").setStreamHandler(
            object : EventChannel.StreamHandler {
                override fun onListen(args: Any?, sink: EventChannel.EventSink) { events = sink }
                override fun onCancel(args: Any?) { events = null }
            },
        )
    }

    private fun prepare() {
        if (ready) return
        YoutubeDL.init(context)
        FFmpeg.init(context)
        ready = true
    }

    private fun run(result: MethodChannel.Result, work: () -> Any?) {
        worker.execute {
            try {
                val value = work()
                main.post { result.success(value) }
            } catch (e: YoutubeDL.CanceledException) {
                main.post { result.error("cancelled", null, null) }
            } catch (e: Throwable) {
                main.post { result.error("failed", e.message ?: e.toString(), null) }
            }
        }
    }

    private fun convert(id: String, url: String, dir: String, format: String): String {
        prepare()
        val out = File(dir).apply { mkdirs() }
        val request = YoutubeDLRequest(url).apply {
            addOption("--no-playlist")
            addOption("--no-mtime")
            addOption("--match-filter", "!is_live")
            addOption("-f", "bestaudio[ext=m4a][audio_channels<=2]/bestaudio[ext=m4a]/bestaudio/best")
            addOption("-x")
            addOption("--audio-format", format)
            addOption("--audio-quality", "0")
            addOption("--write-info-json")
            addOption("--write-thumbnail")
            addOption("--convert-thumbnails", "jpg")
            addOption("-o", "${out.absolutePath}/song.%(ext)s")
        }
        YoutubeDL.execute(request, id) { percent, _, _ ->
            main.post { events?.success(mapOf("id" to id, "percent" to percent.toDouble())) }
        }
        squareCover(File(out, "song.jpg"))
        return out.absolutePath
    }

    /** Cuts off black bars and crops to a square. The original stays if anything goes wrong. */
    private fun squareCover(file: File) {
        try {
            val image = BitmapFactory.decodeFile(file.path) ?: return
            val w = image.width
            val h = image.height
            val line = IntArray(maxOf(w, h))
            fun black(count: Int): Boolean {
                var bright = 0
                for (i in 0 until count) {
                    val c = line[i]
                    if (maxOf(Color.red(c), Color.green(c), Color.blue(c)) > 28) bright++
                }
                return bright * 50 < count
            }
            fun row(y: Int): Boolean { image.getPixels(line, 0, w, 0, y, w, 1); return black(w) }
            fun column(x: Int): Boolean { image.getPixels(line, 0, 1, x, 0, 1, h); return black(h) }
            // Bars never take more than a third from each side; past that it's a dark picture.
            val top = (0 until h / 3).firstOrNull { !row(it) } ?: 0
            val bottom = (0 until h / 3).firstOrNull { !row(h - 1 - it) } ?: 0
            val left = (0 until w / 3).firstOrNull { !column(it) } ?: 0
            val right = (0 until w / 3).firstOrNull { !column(w - 1 - it) } ?: 0
            val side = minOf(w - left - right, h - top - bottom)
            val x = left + (w - left - right - side) / 2
            val y = top + (h - top - bottom - side) / 2
            val next = File(file.path + ".new")
            next.outputStream().use {
                Bitmap.createBitmap(image, x, y, side, side).compress(Bitmap.CompressFormat.JPEG, 92, it)
            }
            next.renameTo(file)
        } catch (e: Exception) {
            Log.w("Pocket", "Cover left as it was", e)
        }
    }
}
