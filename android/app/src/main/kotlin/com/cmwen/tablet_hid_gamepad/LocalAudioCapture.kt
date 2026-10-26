package com.cmwen.tablet_hid_gamepad

import android.Manifest
import android.app.Activity
import android.content.pm.PackageManager
import android.media.AudioFormat
import android.media.AudioRecord
import android.media.MediaRecorder
import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.nio.ByteBuffer
import java.nio.ByteOrder

/** Explicit foreground push-to-talk capture; never records as a result of permission approval. */
class LocalAudioCapture(private val activity: Activity) {
    private val handler = Handler(Looper.getMainLooper())
    private var channel: MethodChannel? = null
    private var permissionResult: MethodChannel.Result? = null
    private var session: Session? = null
    private var disposed = false

    private class Session(val recorder: AudioRecord) {
        @Volatile var running = true
        @Volatile var cancelled = false
        var bytes: ByteArray? = null
        var error: String? = null
        var finished = false
        var stopResult: MethodChannel.Result? = null
    }

    fun attach(messenger: BinaryMessenger) {
        channel = MethodChannel(messenger, "tablet_hid_gamepad/local_audio").also { channel ->
            channel.setMethodCallHandler { call, result ->
                try {
                    check(!disposed) { "Audio capture has been disposed" }
                    when (call.method) {
                        "requestPermission" -> {
                            if (activity.checkSelfPermission(Manifest.permission.RECORD_AUDIO) == PackageManager.PERMISSION_GRANTED) {
                                result.success(true)
                            } else {
                                check(permissionResult == null) { "Microphone permission request already pending" }
                                permissionResult = result
                                activity.requestPermissions(arrayOf(Manifest.permission.RECORD_AUDIO), PERMISSION_REQUEST)
                            }
                        }
                        "start" -> { start(); result.success(null) }
                        "stop" -> stop(result)
                        "cancel" -> { cancel(); result.success(null) }
                        else -> result.notImplemented()
                    }
                } catch (e: Exception) {
                    result.error("audio_capture", e.message, null)
                }
            }
        }
    }

    fun onRequestPermissionsResult(requestCode: Int, grantResults: IntArray): Boolean {
        if (requestCode != PERMISSION_REQUEST) return false
        permissionResult?.success(grantResults.isNotEmpty() && grantResults[0] == PackageManager.PERMISSION_GRANTED)
        permissionResult = null
        return true
    }

    private fun start() {
        check(activity.hasWindowFocus()) { "Recording requires the app in the foreground" }
        check(session == null) { "Stop or cancel the previous recording first" }
        check(activity.checkSelfPermission(Manifest.permission.RECORD_AUDIO) == PackageManager.PERMISSION_GRANTED) {
            "Grant microphone permission before recording"
        }
        val minimum = AudioRecord.getMinBufferSize(SAMPLE_RATE, AudioFormat.CHANNEL_IN_MONO, AudioFormat.ENCODING_PCM_16BIT)
        check(minimum > 0) { "16 kHz microphone capture is unavailable" }
        val recorder = AudioRecord(MediaRecorder.AudioSource.MIC, SAMPLE_RATE,
            AudioFormat.CHANNEL_IN_MONO, AudioFormat.ENCODING_PCM_16BIT, maxOf(minimum, 4096))
        try {
            check(recorder.state == AudioRecord.STATE_INITIALIZED) { "Microphone could not initialize" }
            recorder.startRecording()
            check(recorder.recordingState == AudioRecord.RECORDSTATE_RECORDING) { "Microphone could not start" }
        } catch (e: Exception) {
            recorder.release()
            throw e
        }
        val current = Session(recorder)
        session = current
        Thread({ capture(current) }, "local-push-to-talk").start()
        // Wall-clock bound also covers a microphone read that stalls or returns no samples.
        handler.postDelayed({ if (session === current && current.running) halt(current) }, MAX_SECONDS * 1000L)
    }

    private fun capture(current: Session) {
        val output = ByteBuffer.allocate(SAMPLE_RATE * MAX_SECONDS * 4).order(ByteOrder.LITTLE_ENDIAN)
        val input = ShortArray(2048)
        var failure: String? = null
        try {
            while (current.running && output.remaining() >= 4) {
                val count = current.recorder.read(input, 0, minOf(input.size, output.remaining() / 4))
                if (count < 0) {
                    if (current.running) error("Microphone read failed ($count)")
                    break
                }
                if (count == 0) continue
                for (index in 0 until count) output.putFloat(input[index] / 32768.0f)
            }
        } catch (e: Exception) {
            if (!current.cancelled) failure = e.message ?: "Microphone capture failed"
        } finally {
            current.running = false
            try { current.recorder.stop() } catch (_: Exception) {}
            current.recorder.release()
        }
        val bytes = if (current.cancelled) null else output.array().copyOf(output.position())
        handler.post {
            if (session === current) {
                current.bytes = bytes
                current.error = failure
                current.finished = true
                current.stopResult?.let { finish(current, it) }
            }
        }
    }

    private fun halt(current: Session) {
        current.running = false
        try { current.recorder.stop() } catch (_: Exception) {}
    }

    private fun stop(result: MethodChannel.Result) {
        val current = session ?: error("No active recording")
        check(current.stopResult == null) { "Recording is already stopping" }
        if (current.finished) finish(current, result) else {
            current.stopResult = result
            halt(current)
        }
    }

    private fun finish(current: Session, result: MethodChannel.Result) {
        session = null
        current.stopResult = null
        if (current.error != null) result.error("audio_capture", current.error, null)
        else result.success(current.bytes ?: ByteArray(0))
    }

    /** Call on Activity.onPause so capture cannot continue in the background. */
    fun cancel() {
        val current = session ?: return
        session = null
        current.cancelled = true
        halt(current)
        current.stopResult?.error("audio_cancelled", "Recording cancelled", null)
        current.stopResult = null
    }

    fun dispose() {
        disposed = true
        cancel()
        permissionResult?.success(false)
        permissionResult = null
        channel?.setMethodCallHandler(null)
        channel = null
        handler.removeCallbacksAndMessages(null)
    }

    companion object {
        const val SAMPLE_RATE = 16000
        const val MAX_SECONDS = 30
        private const val PERMISSION_REQUEST = 4182
    }
}
