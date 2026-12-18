package com.sadat.jamaattime

import android.content.Context
import android.util.Log
import androidx.work.CoroutineWorker
import androidx.work.WorkerParameters
import com.sadat.jamaattime.autovibration.AutoVibrationPlugin
import io.flutter.FlutterInjector
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.dart.DartExecutor
import io.flutter.plugin.common.MethodChannel
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.NonCancellable
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeoutOrNull

/**
 * Runs the Dart re-arm inside a FlutterEngine this worker owns end to end.
 *
 * The previous design fired a PendingIntent at home_widget's background
 * receiver and reported success immediately. That engine has no
 * auto-vibration channel (it is registered per-engine in MainActivity, and
 * GeneratedPluginRegistrant cannot see a hand-rolled MethodChannel class), and
 * nothing ever observed whether the Dart work ran — it failed on every single
 * run for weeks without a trace. Owning the engine fixes both: the channel is
 * registered explicitly, and the worker suspends on a completion signal from
 * Dart, retrying with backoff when it never arrives.
 */
class RearmWorker(ctx: Context, params: WorkerParameters) :
    CoroutineWorker(ctx, params) {

    companion object {
        private const val TAG = "JT_BGWORK"
        private const val CHANNEL = "jamaat_time/rearm"
        private const val ENTRYPOINT_LIBRARY =
            "package:jamaat_time/services/background/rearm_entrypoint.dart"
        private const val ENTRYPOINT_FUNCTION = "rearmEntrypoint"

        // Generous: the Dart side does local math plus a best-effort jamaat
        // fetch (8s per missing day, up to 7 days). WorkManager's own hard
        // limit is 10 minutes.
        private const val TIMEOUT_MS = 120_000L
    }

    override suspend fun doWork(): Result {
        Log.i(TAG, "rearm start attempt=$runAttemptCount")
        val done = CompletableDeferred<Unit>()
        var engine: FlutterEngine? = null
        return try {
            // Engine lifecycle must happen on the main thread.
            withContext(Dispatchers.Main) {
                val loader = FlutterInjector.instance().flutterLoader()
                if (!loader.initialized()) {
                    loader.startInitialization(applicationContext)
                }
                loader.ensureInitializationComplete(applicationContext, null)

                // Auto-registers every GeneratedPluginRegistrant plugin
                // (local notifications, home_widget, prefs, Firebase, ...).
                val flutterEngine = FlutterEngine(applicationContext)
                engine = flutterEngine

                // Hand-rolled channel, invisible to the registrant — without
                // this line background vibration re-arm is impossible.
                AutoVibrationPlugin(
                    flutterEngine.dartExecutor.binaryMessenger,
                    applicationContext,
                )

                MethodChannel(
                    flutterEngine.dartExecutor.binaryMessenger,
                    CHANNEL,
                ).setMethodCallHandler { call, result ->
                    if (call.method == "done") {
                        result.success(null)
                        done.complete(Unit)
                    } else {
                        result.notImplemented()
                    }
                }

                flutterEngine.dartExecutor.executeDartEntrypoint(
                    DartExecutor.DartEntrypoint(
                        loader.findAppBundlePath(),
                        ENTRYPOINT_LIBRARY,
                        ENTRYPOINT_FUNCTION,
                    ),
                )
            }

            val finished =
                withTimeoutOrNull(TIMEOUT_MS) { done.await() } != null
            if (finished) {
                Log.i(TAG, "rearm done")
                Result.success()
            } else {
                Log.w(TAG, "rearm timed out after ${TIMEOUT_MS}ms")
                Result.retry()
            }
        } catch (t: Throwable) {
            Log.w(TAG, "rearm failed", t)
            Result.retry()
        } finally {
            // NonCancellable: a stopped worker's job is already cancelled and
            // a plain withContext would skip the cleanup, leaking the engine.
            withContext(NonCancellable + Dispatchers.Main) {
                try {
                    engine?.destroy()
                } catch (t: Throwable) {
                    Log.w(TAG, "engine destroy failed", t)
                }
            }
        }
    }
}
