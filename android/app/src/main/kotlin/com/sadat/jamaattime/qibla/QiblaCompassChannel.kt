package com.sadat.jamaattime.qibla

import android.content.Context
import android.hardware.GeomagneticField
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager
import android.os.Handler
import android.os.Looper
import android.view.Surface
import android.view.WindowManager
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import kotlin.math.abs
import kotlin.math.acos
import kotlin.math.atan2
import kotlin.math.cos
import kotlin.math.sin

/**
 * Streams a true-north compass heading to Dart for the Qibla finder.
 *
 * The listener is registered in [EventChannel.StreamHandler.onListen] and torn down in
 * `onCancel`, so the magnetometer only runs while the Qibla tab is actually on screen —
 * the Dart side cancels its subscription when the tab goes offstage or the app pauses.
 */
class QiblaCompassChannel(messenger: BinaryMessenger, private val context: Context) {

    companion object {
        const val METHOD_CHANNEL_NAME = "jamaat_time/qibla_compass"
        const val EVENT_CHANNEL_NAME = "jamaat_time/qibla_compass/heading"

        /** Below this the needle would jitter without telling the user anything new. */
        private const val MIN_EMIT_DELTA_DEGREES = 0.5

        /** Low-pass weight applied to each new sample; smaller = smoother but laggier. */
        private const val SMOOTHING_ALPHA = 0.15f

        /** Tilt change worth re-emitting for; keeps the hold-flat hint responsive. */
        private const val MIN_EMIT_TILT_DELTA_DEGREES = 3.0
    }

    private val sensorManager =
        context.getSystemService(Context.SENSOR_SERVICE) as? SensorManager

    private val methodChannel = MethodChannel(messenger, METHOD_CHANNEL_NAME)
    private val eventChannel = EventChannel(messenger, EVENT_CHANNEL_NAME)

    init {
        methodChannel.setMethodCallHandler { call, result ->
            when (call.method) {
                "isSupported" -> result.success(isSupported())
                else -> result.notImplemented()
            }
        }
        eventChannel.setStreamHandler(HeadingStreamHandler())
    }

    private fun rotationVector(): Sensor? =
        sensorManager?.getDefaultSensor(Sensor.TYPE_ROTATION_VECTOR)

    private fun accelerometer(): Sensor? =
        sensorManager?.getDefaultSensor(Sensor.TYPE_ACCELEROMETER)

    private fun magnetometer(): Sensor? =
        sensorManager?.getDefaultSensor(Sensor.TYPE_MAGNETIC_FIELD)

    private fun isSupported(): Boolean {
        if (sensorManager == null) return false
        if (rotationVector() != null) return true
        return accelerometer() != null && magnetometer() != null
    }

    private inner class HeadingStreamHandler : EventChannel.StreamHandler, SensorEventListener {

        private var sink: EventChannel.EventSink? = null
        private val mainHandler = Handler(Looper.getMainLooper())

        /** Location of the observer, used only to resolve magnetic declination. */
        private var latitude: Double? = null
        private var longitude: Double? = null

        private val rotationMatrix = FloatArray(9)
        private val remappedMatrix = FloatArray(9)
        private val orientation = FloatArray(3)

        // Fallback path state: the raw accelerometer/magnetometer pair.
        private var gravityReading: FloatArray? = null
        private var magneticReading: FloatArray? = null

        // Smoothing accumulators. Kept as a unit vector rather than a scalar angle so the
        // filter behaves correctly across the 359 -> 0 wrap.
        private var smoothedSin = 0f
        private var smoothedCos = 0f
        private var hasSmoothedValue = false

        private var lastEmittedHeading: Double? = null
        private var lastEmittedAccuracy: Int? = null
        private var lastEmittedTilt: Double? = null

        override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
            sink = events
            val args = arguments as? Map<*, *>
            latitude = (args?.get("lat") as? Number)?.toDouble()
            longitude = (args?.get("lng") as? Number)?.toDouble()

            val manager = sensorManager
            if (manager == null) {
                events?.error("no_sensor_manager", "SensorManager unavailable", null)
                return
            }

            val vector = rotationVector()
            val registered = if (vector != null) {
                manager.registerListener(this, vector, SensorManager.SENSOR_DELAY_UI, mainHandler)
            } else {
                val accel = accelerometer()
                val magnetic = magnetometer()
                if (accel == null || magnetic == null) {
                    false
                } else {
                    manager.registerListener(
                        this, accel, SensorManager.SENSOR_DELAY_UI, mainHandler
                    ) && manager.registerListener(
                        this, magnetic, SensorManager.SENSOR_DELAY_UI, mainHandler
                    )
                }
            }

            if (!registered) {
                manager.unregisterListener(this)
                events?.error("no_compass", "No usable orientation sensor on this device", null)
            }
        }

        override fun onCancel(arguments: Any?) {
            sensorManager?.unregisterListener(this)
            sink = null
            gravityReading = null
            magneticReading = null
            hasSmoothedValue = false
            lastEmittedHeading = null
            lastEmittedAccuracy = null
            lastEmittedTilt = null
        }

        override fun onAccuracyChanged(sensor: Sensor?, accuracy: Int) {
            // Re-emit so a calibration prompt can appear even while the device is held still.
            val heading = lastEmittedHeading ?: return
            if (accuracy == lastEmittedAccuracy) return
            lastEmittedAccuracy = accuracy
            sink?.success(
                mapOf(
                    "heading" to heading,
                    "accuracy" to accuracy,
                    "tilt" to (lastEmittedTilt ?: 0.0),
                )
            )
        }

        override fun onSensorChanged(event: SensorEvent?) {
            if (event == null) return
            val matrixReady = when (event.sensor.type) {
                Sensor.TYPE_ROTATION_VECTOR -> readRotationVector(event)
                Sensor.TYPE_ACCELEROMETER -> {
                    gravityReading = event.values.copyOf()
                    readAccelMagnetometerPair()
                }
                Sensor.TYPE_MAGNETIC_FIELD -> {
                    magneticReading = event.values.copyOf()
                    readAccelMagnetometerPair()
                }
                else -> false
            }
            if (!matrixReady) return

            remapForDisplayRotation()
            SensorManager.getOrientation(remappedMatrix, orientation)

            // orientation[0] is atan2(R[1], R[4]) — the azimuth of the phone's top
            // edge projected onto the horizontal plane. That is exactly the flat
            // compass the dial draws, so it is the single convention used here.
            //
            // Do NOT switch reference axes by tilt. Aiming along the screen normal
            // instead (AXIS_X/AXIS_Z) points out of the *front* of the phone, i.e.
            // back at the user, which reverses the heading; and swapping convention
            // mid-interaction makes the dial jump. The projection above does decay
            // as the phone is tilted toward vertical, so report the tilt and let the
            // UI ask the user to level the phone rather than guessing for them.
            val magneticHeading = Math.toDegrees(orientation[0].toDouble())
            val trueHeading = normalize(magneticHeading + declination())
            emit(smooth(trueHeading), event.accuracy, tiltFromFlat())
        }

        /**
         * Angle between the screen normal and straight up, in degrees: 0 when the
         * phone lies flat face-up, 90 when it is held vertical. Derived from the
         * matrix so it accounts for roll as well as pitch.
         */
        private fun tiltFromFlat(): Double {
            val cosTilt = remappedMatrix[8].coerceIn(-1f, 1f)
            return Math.toDegrees(acos(cosTilt).toDouble())
        }

        private fun readRotationVector(event: SensorEvent): Boolean {
            // Some Samsung firmwares report 5 values here; getRotationMatrixFromVector
            // throws on anything longer than 4, so truncate defensively.
            val values = if (event.values.size > 4) event.values.copyOf(4) else event.values
            return try {
                SensorManager.getRotationMatrixFromVector(rotationMatrix, values)
                true
            } catch (_: IllegalArgumentException) {
                false
            }
        }

        private fun readAccelMagnetometerPair(): Boolean {
            val gravity = gravityReading ?: return false
            val magnetic = magneticReading ?: return false
            return SensorManager.getRotationMatrix(rotationMatrix, null, gravity, magnetic)
        }

        private fun remapForDisplayRotation() {
            val (axisX, axisY) = when (displayRotation()) {
                Surface.ROTATION_90 -> SensorManager.AXIS_Y to SensorManager.AXIS_MINUS_X
                Surface.ROTATION_180 -> SensorManager.AXIS_MINUS_X to SensorManager.AXIS_MINUS_Y
                Surface.ROTATION_270 -> SensorManager.AXIS_MINUS_Y to SensorManager.AXIS_X
                else -> SensorManager.AXIS_X to SensorManager.AXIS_Y
            }
            SensorManager.remapCoordinateSystem(rotationMatrix, axisX, axisY, remappedMatrix)
        }

        @Suppress("DEPRECATION")
        private fun displayRotation(): Int {
            // getDisplay() is unavailable on an application context, so the deprecated
            // WindowManager path is the one that actually works here.
            val windowManager =
                context.getSystemService(Context.WINDOW_SERVICE) as? WindowManager
            return try {
                windowManager?.defaultDisplay?.rotation ?: Surface.ROTATION_0
            } catch (_: Exception) {
                Surface.ROTATION_0
            }
        }

        /**
         * Magnetic-to-true north correction. Negligible in Bangladesh (~0.5 degrees) but
         * material for travellers and for the Saudi Arabia location the app supports.
         */
        private fun declination(): Double {
            val lat = latitude ?: return 0.0
            val lng = longitude ?: return 0.0
            return GeomagneticField(
                lat.toFloat(),
                lng.toFloat(),
                0f,
                System.currentTimeMillis()
            ).declination.toDouble()
        }

        private fun smooth(headingDegrees: Double): Double {
            val radians = Math.toRadians(headingDegrees)
            val sinValue = sin(radians).toFloat()
            val cosValue = cos(radians).toFloat()
            if (!hasSmoothedValue) {
                smoothedSin = sinValue
                smoothedCos = cosValue
                hasSmoothedValue = true
            } else {
                smoothedSin += SMOOTHING_ALPHA * (sinValue - smoothedSin)
                smoothedCos += SMOOTHING_ALPHA * (cosValue - smoothedCos)
            }
            return normalize(
                Math.toDegrees(atan2(smoothedSin.toDouble(), smoothedCos.toDouble()))
            )
        }

        private fun emit(heading: Double, accuracy: Int, tilt: Double) {
            val previous = lastEmittedHeading
            val movedEnough = previous == null ||
                angularDistance(previous, heading) >= MIN_EMIT_DELTA_DEGREES
            val previousTilt = lastEmittedTilt
            val tiltedEnough = previousTilt == null ||
                abs(previousTilt - tilt) >= MIN_EMIT_TILT_DELTA_DEGREES
            if (!movedEnough && !tiltedEnough && accuracy == lastEmittedAccuracy) return
            lastEmittedHeading = heading
            lastEmittedAccuracy = accuracy
            lastEmittedTilt = tilt
            sink?.success(
                mapOf("heading" to heading, "accuracy" to accuracy, "tilt" to tilt)
            )
        }

        private fun angularDistance(from: Double, to: Double): Double {
            val raw = abs(to - from) % 360.0
            return if (raw > 180.0) 360.0 - raw else raw
        }

        private fun normalize(degrees: Double): Double = ((degrees % 360.0) + 360.0) % 360.0
    }
}
