package io.github.carsonburke.lesswrong

import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import androidx.concurrent.futures.CallbackToFutureAdapter
import androidx.concurrent.futures.CallbackToFutureAdapter.Completer
import androidx.work.Constraints
import androidx.work.ExistingPeriodicWorkPolicy
import androidx.work.ListenableWorker
import androidx.work.NetworkType
import androidx.work.PeriodicWorkRequestBuilder
import androidx.work.WorkManager
import androidx.work.WorkerParameters
import com.dexterous.flutterlocalnotifications.FlutterLocalNotificationsPlugin
import com.github.dart_lang.jni.JniPlugin
import com.google.common.util.concurrent.ListenableFuture
import com.it_nomads.fluttersecurestorage.FlutterSecureStoragePlugin
import io.flutter.FlutterInjector
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.dart.DartExecutor.DartEntrypoint
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugins.sharedpreferences.SharedPreferencesPlugin
import java.util.concurrent.TimeUnit

/**
 * Has Dart ask the site for notifications, every so often and whether or not
 * the app is open. The other half is `NotificationPoller`.
 *
 * The engine gets only the plugins this takes. With all of them would come
 * audio_service, which starts the whole app as soon as it is registered.
 */
class NotificationCheck(context: Context, parameters: WorkerParameters) :
    ListenableWorker(context, parameters) {
    private val mainThread = Handler(Looper.getMainLooper())
    private var engine: FlutterEngine? = null

    override fun startWork(): ListenableFuture<Result> =
        CallbackToFutureAdapter.getFuture { completer ->
            val loader = FlutterInjector.instance().flutterLoader()
            loader.startInitialization(applicationContext)
            loader.ensureInitializationCompleteAsync(applicationContext, null, mainThread) {
                if (!isStopped) check(loader.findAppBundlePath(), completer)
            }
            "Notification check"
        }

    private fun check(bundlePath: String, completer: Completer<Result>) {
        val engine = FlutterEngine(applicationContext, null, false)
        this.engine = engine
        engine.plugins.add(
            setOf(
                FlutterLocalNotificationsPlugin(),
                FlutterSecureStoragePlugin(),
                SharedPreferencesPlugin(),
                // What shared_preferences reaches Android through.
                JniPlugin(),
            ),
        )
        MethodChannel(engine.dartExecutor, CHANNEL).setMethodCallHandler { call, reply ->
            if (call.method == "finish") {
                reply.success(null)
                completer.set(if (call.arguments == true) Result.success() else Result.retry())
                mainThread.post(::destroyEngine)
            } else {
                reply.notImplemented()
            }
        }
        engine.dartExecutor.executeDartEntrypoint(
            DartEntrypoint(bundlePath, DART_LIBRARY, "pollNotifications"),
        )
    }

    override fun onStopped() {
        mainThread.post(::destroyEngine)
    }

    private fun destroyEngine() {
        engine?.destroy()
        engine = null
    }

    companion object {
        private const val CHANNEL = "io.github.carsonburke.lesswrong/notification_check"
        private const val DART_LIBRARY =
            "package:lesswrong_app/background/notification_poller.dart"
        private const val WORK_NAME = "notification-check"
        private const val FREQUENCY_MINUTES = 30L

        /** Lets the app turn the checks on and off, and ask to be let to notify. */
        fun register(messenger: BinaryMessenger, context: Context) {
            val workManager = WorkManager.getInstance(context)
            MethodChannel(messenger, CHANNEL).setMethodCallHandler { call, reply ->
                when (call.method) {
                    "schedule" -> {
                        schedule(workManager)
                        reply.success(null)
                    }
                    "cancel" -> {
                        workManager.cancelUniqueWork(WORK_NAME)
                        reply.success(null)
                    }
                    "openSettings" -> {
                        openSettings(context)
                        reply.success(null)
                    }
                    else -> reply.notImplemented()
                }
            }
        }

        private fun openSettings(context: Context) {
            val intent =
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                        .putExtra(Settings.EXTRA_APP_PACKAGE, context.packageName)
                } else {
                    Intent(
                        Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                        Uri.fromParts("package", context.packageName, null),
                    )
                }
            context.startActivity(intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        }

        private fun schedule(workManager: WorkManager) {
            val request =
                PeriodicWorkRequestBuilder<NotificationCheck>(FREQUENCY_MINUTES, TimeUnit.MINUTES)
                    .setConstraints(
                        Constraints.Builder()
                            .setRequiredNetworkType(NetworkType.CONNECTED)
                            .build(),
                    )
                    .build()
            workManager.enqueueUniquePeriodicWork(
                WORK_NAME,
                ExistingPeriodicWorkPolicy.KEEP,
                request,
            )
        }
    }
}
