package com.crn.usync

import android.app.NotificationChannel
import android.app.NotificationManager
import android.content.Intent
import android.media.AudioManager
import android.os.Build
import android.os.Bundle
import android.view.WindowManager
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors

class MainActivity : FlutterFragmentActivity() {
    /// The private chat is open: screenshots, screen recording and the app-switcher preview
    /// stay blocked for as long as it is, including across pause and resume.
    private var secureScreen = false

    /// What other apps share to Usync (see ShareIntake): read off the main thread, then handed to Dart.
    /// Dart asks for what arrived before it was ready ("initial"); later shares are pushed ("shared").
    private var shareChannel: MethodChannel? = null
    private val shareWorker = Executors.newSingleThreadExecutor()
    private var dartReady = false
    private var reading = 0
    private var pendingShare: Map<String, Any?>? = null
    private var waitingForInitial: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        shareChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "usync/share").also { channel ->
            channel.setMethodCallHandler { call, result ->
                if (call.method == "initial") {
                    dartReady = true
                    val ready = pendingShare
                    when {
                        ready != null -> { pendingShare = null; result.success(ready) }
                        reading > 0 -> waitingForInitial = result // still copying: answer when it is done
                        else -> result.success(null)
                    }
                } else {
                    result.notImplemented()
                }
            }
        }
        // The chat's sounds and vibrations follow the ringer switch (see ChatSound).
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "usync/ringer")
            .setMethodCallHandler { call, result ->
                if (call.method == "mode") {
                    result.success(
                        when (getSystemService(AudioManager::class.java).ringerMode) {
                            AudioManager.RINGER_MODE_SILENT -> "silent"
                            AudioManager.RINGER_MODE_VIBRATE -> "vibrate"
                            else -> "normal"
                        }
                    )
                } else {
                    result.notImplemented()
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "usync/secure_screen")
            .setMethodCallHandler { call, result ->
                if (call.method == "set") {
                    secureScreen = call.arguments as? Boolean ?: false
                    if (secureScreen) {
                        window.setFlags(WindowManager.LayoutParams.FLAG_SECURE, WindowManager.LayoutParams.FLAG_SECURE)
                    } else {
                        window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
                    }
                    result.success(null)
                } else {
                    result.notImplemented()
                }
            }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        createSilentChannel()
        ShareIntake.cleanUp(this)
        handleShare(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        handleShare(intent)
    }

    private fun handleShare(intent: Intent?) {
        if (!ShareIntake.isShare(intent)) return
        val shared = intent!!
        // Handled once: a later recreation of the activity must not stage it again.
        setIntent(Intent(this, MainActivity::class.java))
        reading++
        shareWorker.execute {
            val payload = try { ShareIntake.read(applicationContext, shared) } catch (e: Exception) { null }
            runOnUiThread {
                reading--
                if (payload == null) {
                    waitingForInitial?.success(null)
                    waitingForInitial = null
                } else if (dartReady && waitingForInitial == null) {
                    shareChannel?.invokeMethod("shared", payload)
                } else if (waitingForInitial != null) {
                    waitingForInitial?.success(payload)
                    waitingForInitial = null
                } else {
                    pendingShare = payload
                }
            }
        }
    }

    // With the app lock on, the app-switcher preview is blank. FLAG_SECURE is only set
    // while the activity is paused, so screenshots work normally in the app and the
    // notification shade (which does not pause it) leaves the app untouched.
    override fun onPause() {
        super.onPause()
        // Flutter's SharedPreferences plugin stores values under the "flutter." prefix.
        val prefs = getSharedPreferences("FlutterSharedPreferences", MODE_PRIVATE)
        if (prefs.getBoolean("flutter.app_lock", true)) {
            window.setFlags(WindowManager.LayoutParams.FLAG_SECURE, WindowManager.LayoutParams.FLAG_SECURE)
        }
    }

    override fun onResume() {
        super.onResume()
        if (!secureScreen) window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
    }

    /// Location alerts use this channel: low importance means no sound and no
    /// heads-up popup. The id must match the one in the send-push Edge Function.
    private fun createSilentChannel() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val channel = NotificationChannel(
            "usync_silent",
            "Location alerts",
            NotificationManager.IMPORTANCE_LOW,
        ).apply {
            description = "Quiet alerts when your partner checks your location"
            setSound(null, null)
            enableVibration(false)
        }
        getSystemService(NotificationManager::class.java).createNotificationChannel(channel)
    }
}
