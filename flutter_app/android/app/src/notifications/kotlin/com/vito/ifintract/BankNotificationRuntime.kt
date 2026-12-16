package com.vito.ifintract

import android.Manifest
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import io.flutter.plugin.common.EventChannel
import java.util.concurrent.Executors

object BankNotificationRuntime {
    val worker = Executors.newSingleThreadExecutor()
    private val main = Handler(Looper.getMainLooper())
    @Volatile var foreground = false
    @Volatile var connected = false
    @Volatile var error = ""
    @Volatile var sink: EventChannel.EventSink? = null
    @Volatile var pendingOpenId: String? = null
    private const val channelId = "bank_transaction_inbox"
    const val openExtra = "ifintrack_bank_notification_id"

    fun emit(type: String, id: String? = null) {
        main.post { sink?.success(mapOf("type" to type, "id" to id)) }
    }

    fun accessGranted(context: Context): Boolean {
        val component = ComponentName(context, BankNotificationListener::class.java)
        return Settings.Secure.getString(context.contentResolver, "enabled_notification_listeners")
            ?.split(':')?.mapNotNull(ComponentName::unflattenFromString)?.contains(component) == true
    }

    fun notificationsGranted(context: Context): Boolean =
        (Build.VERSION.SDK_INT < 33 || context.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED) &&
            (Build.VERSION.SDK_INT < 24 || context.getSystemService(NotificationManager::class.java).areNotificationsEnabled())

    fun status(context: Context, owner: String): Map<String, Any?> {
        val summary = try { BankNotificationStore(context).stateSummary(owner) }
        catch (_: Exception) { error = "Antrean terenkripsi belum dapat dibaca. Data tetap disimpan; coba buka kembali setelah perangkat terbuka."; emptyMap() }
        return summary + mapOf("supported" to (Build.VERSION.SDK_INT >= 23), "permissionGranted" to accessGranted(context),
            "notificationsGranted" to notificationsGranted(context), "connected" to connected,
            "lastError" to (error.ifBlank { summary["lastError"] as? String ?: "" }))
    }

    fun notifyInbox(context: Context, id: String?, full: Boolean = false, storageError: Boolean = false) {
        if (!notificationsGranted(context) || (foreground && !full && !storageError)) return
        val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (Build.VERSION.SDK_INT >= 26) {
            manager.createNotificationChannel(NotificationChannel(channelId, "Transaksi bank tertunda", NotificationManager.IMPORTANCE_HIGH).apply {
                description = "Pengingat untuk memilih rekening dan kategori transaksi bank."
                lockscreenVisibility = Notification.VISIBILITY_PRIVATE
            })
        }
        val intent = Intent(context, MainActivity::class.java).setFlags(Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP)
            .putExtra(openExtra, id ?: "inbox")
        val pending = PendingIntent.getActivity(context, id?.hashCode() ?: 9001, intent,
            PendingIntent.FLAG_UPDATE_CURRENT or (if (Build.VERSION.SDK_INT >= 23) PendingIntent.FLAG_IMMUTABLE else 0))
        val builder = if (Build.VERSION.SDK_INT >= 26) Notification.Builder(context, channelId) else Notification.Builder(context)
        builder.setSmallIcon(R.drawable.ic_bank_notification).setContentIntent(pending).setAutoCancel(true)
            .setVisibility(Notification.VISIBILITY_PRIVATE).setCategory(Notification.CATEGORY_REMINDER)
            .setContentTitle(when { full -> "Antrean transaksi penuh"; storageError -> "Penangkapan transaksi perlu diperiksa"; else -> "Transaksi bank siap dicatat" })
            .setContentText(when { full -> "Penangkapan dijeda. Buka antrean dan periksa notifikasi bank terbaru."; storageError -> "Buka iFintrack untuk memeriksa penyimpanan lokal."; else -> "Pilih rekening dan kategori di iFintrack. Draf tersimpan di perangkat." })
            .setPriority(Notification.PRIORITY_HIGH).setOnlyAlertOnce(true)
        try { manager.notify(id?.hashCode() ?: 9001, builder.build()) } catch (_: SecurityException) { /* user revoked permission */ }
    }
}
