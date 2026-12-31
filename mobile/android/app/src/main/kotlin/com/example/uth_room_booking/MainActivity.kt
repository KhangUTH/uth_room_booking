package com.example.uth_room_booking

import android.Manifest
import android.app.Notification
import android.app.NotificationManager
import android.app.NotificationChannel
import android.app.PendingIntent
import android.content.ActivityNotFoundException
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.drawable.Icon
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import com.google.firebase.messaging.FirebaseMessaging
import com.google.firebase.messaging.FirebaseMessagingService
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

// Re-read the latest token through the authenticated Flutter session. Never
// bind a token to a user from a background service or persist it here.
class PushTokenService : FirebaseMessagingService() {
    companion object {
        var listener: (() -> Unit)? = null
    }

    override fun onNewToken(token: String) {
        Handler(Looper.getMainLooper()).post { listener?.invoke() }
    }
}

class MainActivity : FlutterActivity() {
    private val tokenChanged: () -> Unit = {
        notificationChannel?.invokeMethod("pushTokenChanged", null)
    }
    private val settingsRequestCode = 12061
    private val firstLaunchPermissionsRequestCode = 1001
    private var settingsResult: MethodChannel.Result? = null
    private var firstLaunchPermissionsResult: MethodChannel.Result? = null
    private var notificationChannel: MethodChannel? = null
    private var networkStatus: AndroidNetworkStatus? = null

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        if (intent.hasExtra("uth_notice_id")) notificationChannel?.invokeMethod("noticeTapped", null)
    }
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        networkStatus = AndroidNetworkStatus(this, flutterEngine.dartExecutor.binaryMessenger)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            getSystemService(NotificationManager::class.java).createNotificationChannels(
                listOf(
                    NotificationChannel("uth_updates", "Thông báo UTH Lab", NotificationManager.IMPORTANCE_DEFAULT),
                    NotificationChannel("uth_foreground_updates", "Thông báo khi đang mở UTH Lab", NotificationManager.IMPORTANCE_HIGH)
                )
            )
        }
        val channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "uth_room_booking/app_settings")
        notificationChannel = channel
        PushTokenService.listener = tokenChanged
        channel
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "open" -> result.success(openAppSettings())
                    "openAndWait" -> {
                        if (settingsResult != null || !openAppSettings(settingsRequestCode)) {
                            result.success(false)
                        } else {
                            settingsResult = result
                        }
                    }
                    "takeNoticeId" -> {
                        val id = intent.getStringExtra("uth_notice_id")?.toLongOrNull()
                        intent.removeExtra("uth_notice_id")
                        result.success(id)
                    }
                    "pushToken" -> FirebaseMessaging.getInstance().token.addOnCompleteListener { task ->
                        if (task.isSuccessful) result.success(task.result)
                        else result.error("push_token_failed", null, null)
                    }
                    "showForegroundNotification" -> {
                        val id = call.argument<Number>("id")?.toLong()
                        val title = call.argument<String>("title")
                        val body = call.argument<String>("body")
                        result.success(
                            id != null && title != null && body != null &&
                                showForegroundNotification(id, title, body)
                        )
                    }
                    "status" -> result.success(mapOf(
                        "notifications" to if (getSystemService(NotificationManager::class.java)
                                .areNotificationsEnabled()) "granted" else "denied",
                        "camera" to if (checkSelfPermission(Manifest.permission.CAMERA) ==
                                PackageManager.PERMISSION_GRANTED) "granted" else "denied",
                        "photos" to "notRequired",
                        "microphone" to if (checkSelfPermission(Manifest.permission.RECORD_AUDIO) ==
                                PackageManager.PERMISSION_GRANTED) "granted" else "denied"
                    ))
                    "requestOnFirstLaunch" -> requestFirstLaunchPermissions(result)
                    else -> result.notImplemented()
                }
            }
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        firstLaunchPermissionsResult?.success(false)
        firstLaunchPermissionsResult = null
        if (PushTokenService.listener === tokenChanged) PushTokenService.listener = null
        notificationChannel = null
        networkStatus?.dispose()
        networkStatus = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    private fun showForegroundNotification(id: Long, title: String, body: String): Boolean {
        val manager = getSystemService(NotificationManager::class.java)
        if (!manager.areNotificationsEnabled()) return false
        val launchIntent = Intent(this, MainActivity::class.java)
            .addFlags(Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP)
            .putExtra("uth_notice_id", id.toString())
        val openApp = PendingIntent.getActivity(
            this, id.toInt(), launchIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
        val notification = foregroundNotificationBuilder()
            .setLargeIcon(Icon.createWithResource(this, applicationInfo.icon))
            .setContentTitle(title)
            .setContentText(body)
            .setStyle(Notification.BigTextStyle().bigText(body))
            .setContentIntent(openApp)
            .setVisibility(Notification.VISIBILITY_PRIVATE)
            .setPublicVersion(
                foregroundNotificationBuilder()
                    .setContentTitle("UTH Lab")
                    .setContentText("Bạn có thông báo mới.")
                    .build()
            )
            .setOnlyAlertOnce(true)
            .setAutoCancel(true)
            .build()
        manager.notify("uth-notice-$id", 0, notification)
        return true
    }

    @Suppress("DEPRECATION")
    private fun foregroundNotificationBuilder(): Notification.Builder {
        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(this, "uth_foreground_updates")
        } else {
            Notification.Builder(this)
        }
        return builder.setSmallIcon(R.drawable.ic_notification)
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == settingsRequestCode) {
            settingsResult?.success(true)
            settingsResult = null
        }
    }

    @Suppress("DEPRECATION")
    private fun openAppSettings(requestCode: Int? = null): Boolean {
        val intent = Intent(
            Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
            Uri.fromParts("package", packageName, null)
        )
        return try {
            if (requestCode == null) startActivity(intent)
            else startActivityForResult(intent, requestCode)
            true
        } catch (_: ActivityNotFoundException) {
            false
        }
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == firstLaunchPermissionsRequestCode) {
            firstLaunchPermissionsResult?.success(true)
            firstLaunchPermissionsResult = null
        }
    }

    private fun requestFirstLaunchPermissions(result: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M) {
            result.success(true)
            return
        }
        val preferences = getSharedPreferences("app_permissions", MODE_PRIVATE)
        val firstLaunchKey = "initial_permissions_requested"
        if (preferences.getBoolean(firstLaunchKey, false)) {
            result.success(true)
            return
        }

        val permissions = buildList {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                add(Manifest.permission.POST_NOTIFICATIONS)
            }
            add(Manifest.permission.CAMERA)
            add(Manifest.permission.RECORD_AUDIO)
        }.filter { checkSelfPermission(it) != PackageManager.PERMISSION_GRANTED }

        preferences.edit().putBoolean(firstLaunchKey, true).apply()
        if (permissions.isEmpty()) {
            result.success(true)
        } else {
            firstLaunchPermissionsResult = result
            requestPermissions(permissions.toTypedArray(), firstLaunchPermissionsRequestCode)
        }
    }
}
