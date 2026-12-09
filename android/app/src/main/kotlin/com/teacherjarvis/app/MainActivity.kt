package com.teacherjarvis.app

import android.app.ActivityManager
import android.app.NotificationManager
import android.content.Context
import android.content.Intent
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager
import android.media.AudioManager
import android.media.MediaRecorder
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.PowerManager
import android.provider.Settings
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import kotlin.math.sqrt

class MainActivity : FlutterActivity(), SensorEventListener {
    private val channelName = "com.teacherjarvis/engagement"

    private var sensorManager: SensorManager? = null
    private var movementCount = 0
    private var lastPeakTimeMs = 0L
    private var mediaRecorder: MediaRecorder? = null
    private var recordingPath: String? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O_MR1) {
            setShowWhenLocked(true)
            setTurnScreenOn(true)
        } else {
            @Suppress("DEPRECATION")
            window.addFlags(
                WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED or
                    WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON or
                    WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON
            )
        }
    }

    override fun onDestroy() {
        stopMotionDetector()
        stopRecorderSafe()
        super.onDestroy()
    }

    override fun onSensorChanged(event: SensorEvent?) {
        if (event == null || event.sensor.type != Sensor.TYPE_ACCELEROMETER) return
        val x = event.values[0]
        val y = event.values[1]
        val z = event.values[2]
        val gForce = sqrt((x * x + y * y + z * z).toDouble())
        val now = System.currentTimeMillis()
        // Detect vigorous step/shake impulse (> 14.5 m/s^2 with 280ms debounce)
        if (gForce > 14.5 && now - lastPeakTimeMs > 280L) {
            lastPeakTimeMs = now
            movementCount += 1
        }
    }

    override fun onAccuracyChanged(sensor: Sensor?, accuracy: Int) {}

    private fun startMotionDetector() {
        movementCount = 0
        sensorManager = getSystemService(Context.SENSOR_SERVICE) as SensorManager
        val accel = sensorManager?.getDefaultSensor(Sensor.TYPE_ACCELEROMETER)
        if (accel != null) {
            sensorManager?.registerListener(this, accel, SensorManager.SENSOR_DELAY_GAME)
        }
    }

    private fun stopMotionDetector() {
        sensorManager?.unregisterListener(this)
    }

    private fun stopRecorderSafe(): String? {
        return try {
            mediaRecorder?.stop()
            mediaRecorder?.release()
            mediaRecorder = null
            recordingPath
        } catch (e: Exception) {
            mediaRecorder?.release()
            mediaRecorder = null
            null
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "startScreenPinning" -> {
                        try {
                            startLockTask()
                            result.success(true)
                        } catch (e: Exception) {
                            result.success(false)
                        }
                    }
                    "stopScreenPinning" -> {
                        try {
                            stopLockTask()
                            result.success(true)
                        } catch (e: Exception) {
                            result.success(false)
                        }
                    }
                    "isScreenPinned" -> {
                        val am = getSystemService(Context.ACTIVITY_SERVICE) as ActivityManager
                        val pinned = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                            am.lockTaskModeState != ActivityManager.LOCK_TASK_MODE_NONE
                        } else {
                            @Suppress("DEPRECATION")
                            am.isInLockTaskMode
                        }
                        result.success(pinned)
                    }
                    "isIgnoringBatteryOptimizations" -> {
                        val pm = getSystemService(Context.POWER_SERVICE) as PowerManager
                        result.success(pm.isIgnoringBatteryOptimizations(packageName))
                    }
                    "requestIgnoreBatteryOptimizations" -> {
                        try {
                            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                                val intent = Intent(Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS).apply {
                                    data = Uri.parse("package:$packageName")
                                }
                                startActivity(intent)
                            }
                            result.success(true)
                        } catch (_: Exception) {
                            result.success(false)
                        }
                    }
                    "isDndEnabled" -> {
                        val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
                        val filter = nm.currentInterruptionFilter
                        result.success(filter != NotificationManager.INTERRUPTION_FILTER_ALL)
                    }
                    "openDndSettings" -> {
                        try {
                            val intent = Intent(Settings.ACTION_NOTIFICATION_POLICY_ACCESS_SETTINGS)
                            startActivity(intent)
                            result.success(true)
                        } catch (_: Exception) {
                            result.success(false)
                        }
                    }
                    "getAlarmVolumeRatio" -> {
                        val audio = getSystemService(Context.AUDIO_SERVICE) as AudioManager
                        val current = audio.getStreamVolume(AudioManager.STREAM_ALARM)
                        val max = audio.getStreamMaxVolume(AudioManager.STREAM_ALARM).coerceAtLeast(1)
                        result.success(current.toDouble() / max.toDouble())
                    }
                    "syncAlarmBootPreference" -> {
                        val enabled = call.argument<Boolean>("enabled") ?: false
                        val wakeTime = call.argument<String>("wakeTime") ?: "07:00"
                        val scheduledLabel = call.argument<String>("scheduledLabel") ?: wakeTime
                        val prefs = getSharedPreferences("jarvis_alarm_prefs", Context.MODE_PRIVATE)
                        prefs.edit()
                            .putBoolean("alarm_enabled", enabled)
                            .putString("wake_time", wakeTime)
                            .putString("scheduled_label", scheduledLabel)
                            .apply()
                        result.success(true)
                    }
                    "startMotionDetector" -> {
                        startMotionDetector()
                        result.success(true)
                    }
                    "getMovementCount" -> {
                        result.success(movementCount)
                    }
                    "stopMotionDetector" -> {
                        stopMotionDetector()
                        result.success(true)
                    }
                    "startVoiceRecording" -> {
                        val path = call.argument<String>("filePath")
                        if (path.isNullOrBlank()) {
                            result.success(false)
                            return@setMethodCallHandler
                        }
                        try {
                            File(path).parentFile?.mkdirs()
                            stopRecorderSafe()
                            val rec = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                                MediaRecorder(this)
                            } else {
                                @Suppress("DEPRECATION")
                                MediaRecorder()
                            }
                            rec.setAudioSource(MediaRecorder.AudioSource.MIC)
                            rec.setOutputFormat(MediaRecorder.OutputFormat.MPEG_4)
                            rec.setAudioEncoder(MediaRecorder.AudioEncoder.AAC)
                            rec.setAudioEncodingBitRate(96000)
                            rec.setAudioSamplingRate(44100)
                            rec.setOutputFile(path)
                            rec.prepare()
                            rec.start()
                            mediaRecorder = rec
                            recordingPath = path
                            result.success(true)
                        } catch (e: Exception) {
                            result.success(false)
                        }
                    }
                    "stopVoiceRecording" -> {
                        val out = stopRecorderSafe()
                        result.success(out)
                    }
                    else -> result.notImplemented()
                }
            }
    }
}
