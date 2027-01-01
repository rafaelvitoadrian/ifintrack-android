package com.vito.ifintract

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

class MainActivity: FlutterActivity() {
    private var chatMedia: ChatMediaBridge? = null
    private val main = Handler(Looper.getMainLooper())
    private var notificationPermissionResult: MethodChannel.Result? = null

    override fun onCreate(savedInstanceState: Bundle?) { super.onCreate(savedInstanceState); hideFromRecents() }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        chatMedia = ChatMediaBridge(this, flutterEngine.dartExecutor.binaryMessenger)
        val context = applicationContext
        EventChannel(flutterEngine.dartExecutor.binaryMessenger, "ifintrack/bank_notification_events")
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    BankNotificationRuntime.sink = events
                }
                override fun onCancel(arguments: Any?) { BankNotificationRuntime.sink = null }
            })
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "ifintrack/bank_notifications")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "openSettings" -> {
                        try { startActivity(Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS)); result.success(true) }
                        catch (_: Exception) { result.error("settings_unavailable", "Pengaturan akses notifikasi tidak tersedia pada perangkat ini.", null) }
                    }
                    "requestNotificationPermission" -> {
                        if (Build.VERSION.SDK_INT >= 33 && checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED) {
                            if (notificationPermissionResult != null) {
                                result.error("permission_busy", "Permintaan izin masih terbuka.", null)
                            } else {
                                notificationPermissionResult = result
                                requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), 7271)
                            }
                        } else result.success(false)
                    }
                    "consumeOpenId" -> {
                        result.success(BankNotificationRuntime.pendingOpenId)
                        BankNotificationRuntime.pendingOpenId = null
                    }
                    "status", "setEnabled", "syncOwner", "list", "update" -> {
                        val owner = call.argument<String>("owner").orEmpty()
                        BankNotificationRuntime.worker.execute {
                            try {
                                val store = BankNotificationStore(context)
                                val value: Any? = when (call.method) {
                                    "status" -> BankNotificationRuntime.status(context, owner)
                                    "list" -> store.list(owner)
                                    "syncOwner" -> { store.syncOwner(owner); BankNotificationRuntime.status(context, owner) }
                                    "setEnabled" -> {
                                        store.setEnabled(call.argument<Boolean>("enabled") == true, owner)
                                        BankNotificationRuntime.error = ""
                                        BankNotificationRuntime.status(context, owner)
                                    }
                                    else -> {
                                        val id = call.argument<String>("id").orEmpty()
                                        val updated = store.update(owner, id, call.argument<Map<String, Any?>>("patch") ?: emptyMap<String, Any?>())
                                        BankNotificationRuntime.emit("updated", id)
                                        updated
                                    }
                                }
                                main.post { result.success(value) }
                            } catch (error: Exception) {
                                val message = when (error) {
                                    is IllegalArgumentException, is IllegalStateException -> error.message ?: "Antrean tidak dapat diperbarui."
                                    else -> "Penyimpanan lokal tidak tersedia. Draf lama dipertahankan; tidak ada transaksi yang dikirim."
                                }
                                main.post { result.error("bank_queue_error", message, null) }
                            }
                        }
                    }
                    else -> result.notImplemented()
                }
            }
        handleOpenIntent(intent)
    }

    private fun handleOpenIntent(intent: Intent?) {
        val id = intent?.getStringExtra(BankNotificationRuntime.openExtra)?.takeIf { it.length <= 64 } ?: return
        BankNotificationRuntime.pendingOpenId = id
        BankNotificationRuntime.emit("open", id)
        intent.removeExtra(BankNotificationRuntime.openExtra)
    }

    override fun onNewIntent(intent: Intent) { super.onNewIntent(intent); handleOpenIntent(intent) }
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (chatMedia?.onActivityResult(requestCode, resultCode, data) != true) super.onActivityResult(requestCode, resultCode, data)
    }
    override fun onDestroy() { chatMedia?.close(); super.onDestroy() }
    override fun onResume() { super.onResume(); BankNotificationRuntime.foreground = true; BankNotificationRuntime.emit("status") }
    override fun onPause() { BankNotificationRuntime.foreground = false; super.onPause() }
    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == 7271) {
            notificationPermissionResult?.success(grantResults.firstOrNull() == PackageManager.PERMISSION_GRANTED)
            notificationPermissionResult = null
            BankNotificationRuntime.emit("status")
        }
    }
}
