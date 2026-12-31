package com.libreamp.kashou

import android.media.AudioFormat
import android.media.MediaCodec
import android.media.MediaExtractor
import android.media.MediaFormat
import android.os.Handler
import android.os.Looper
import android.os.Process
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.util.concurrent.Executors
import kotlin.math.sqrt

object Waveform {
    private val worker = Executors.newSingleThreadExecutor()
    private val main = Handler(Looper.getMainLooper())

    fun attach(messenger: BinaryMessenger) =
        MethodChannel(messenger, "com.libreamp.kashou/waveform").setMethodCallHandler { call, result ->
            if (call.method != "read") return@setMethodCallHandler result.notImplemented()
            val path = call.argument<String>("path")!!
            val bars = call.argument<Int>("bars")!!
            worker.execute {
                Process.setThreadPriority(Process.THREAD_PRIORITY_BACKGROUND)
                val levels = runCatching { read(path, bars) }.getOrNull()
                main.post { result.success(levels) }
            }
        }

    private fun read(path: String, bars: Int): DoubleArray? {
        val source = MediaExtractor()
        var codec: MediaCodec? = null
        try {
            source.setDataSource(path)
            val track = (0 until source.trackCount).firstOrNull {
                source.getTrackFormat(it).getString(MediaFormat.KEY_MIME).orEmpty().startsWith("audio/")
            } ?: return null
            source.selectTrack(track)
            val format = source.getTrackFormat(track)
            val length = format.getLong(MediaFormat.KEY_DURATION)
            codec = MediaCodec.createDecoderByType(format.getString(MediaFormat.KEY_MIME)!!)
            codec.configure(format, null, null, 0)
            codec.start()
            return decode(source, codec, length, bars)
        } finally {
            codec?.release()
            source.release()
        }
    }

    private fun decode(source: MediaExtractor, codec: MediaCodec, length: Long, bars: Int): DoubleArray? {
        val sums = DoubleArray(bars)
        val counts = IntArray(bars)
        val info = MediaCodec.BufferInfo()
        var fed = false
        var idle = 0
        while (idle < 50) {
            if (!fed) {
                val slot = codec.dequeueInputBuffer(0)
                if (slot >= 0) {
                    val size = source.readSampleData(codec.getInputBuffer(slot)!!, 0)
                    fed = size < 0
                    if (fed) {
                        codec.queueInputBuffer(slot, 0, 0, 0, MediaCodec.BUFFER_FLAG_END_OF_STREAM)
                    } else {
                        codec.queueInputBuffer(slot, 0, size, source.sampleTime, 0)
                        source.advance()
                    }
                }
            }
            val slot = codec.dequeueOutputBuffer(info, 10_000)
            if (slot < 0) {
                idle++
                continue
            }
            idle = 0
            val bar = (info.presentationTimeUs * bars / length).toInt().coerceIn(0, bars - 1)
            val format = codec.outputFormat
            val out = codec.getOutputBuffer(slot)!!
            out.position(info.offset).limit(info.offset + info.size)
            counts[bar] += add(out.order(ByteOrder.nativeOrder()), format, bar, sums)
            codec.releaseOutputBuffer(slot, false)
            if (info.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM != 0) {
                return DoubleArray(bars) { if (counts[it] == 0) 0.0 else sqrt(sums[it] / counts[it]) }
            }
        }
        return null
    }

    private fun add(out: ByteBuffer, format: MediaFormat, bar: Int, sums: DoubleArray): Int {
        val float = format.containsKey(MediaFormat.KEY_PCM_ENCODING) &&
            format.getInteger(MediaFormat.KEY_PCM_ENCODING) == AudioFormat.ENCODING_PCM_FLOAT
        val step = (if (float) 4 else 2) * format.getInteger(MediaFormat.KEY_CHANNEL_COUNT) * 4
        var count = 0
        for (at in out.position() until out.limit() - 3 step step) {
            val x = if (float) out.getFloat(at).toDouble() else out.getShort(at) / 32768.0
            sums[bar] += x * x
            count++
        }
        return count
    }
}
