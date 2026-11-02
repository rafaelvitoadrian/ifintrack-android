package com.vito.ifintract

import android.app.Notification
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification

class BankNotificationListener : NotificationListenerService() {
    override fun onListenerConnected() {
        BankNotificationRuntime.connected = true
        BankNotificationRuntime.emit("status")
        // Reconcile only notifications posted after capture was explicitly enabled, including service restarts.
        try { activeNotifications?.forEach(::onNotificationPosted) } catch (_: SecurityException) { }
    }

    override fun onListenerDisconnected() {
        BankNotificationRuntime.connected = false
        BankNotificationRuntime.emit("status")
    }

    override fun onNotificationPosted(sbn: StatusBarNotification?) {
        if (sbn == null || sbn.packageName !in BankNotificationParser.packages) return
        val notification = sbn.notification
        if (notification.flags and Notification.FLAG_GROUP_SUMMARY != 0 || notification.flags and Notification.FLAG_ONGOING_EVENT != 0) return
        val extras = notification.extras
        val title = extras.getCharSequence(Notification.EXTRA_TITLE)?.toString().orEmpty()
        val bigText = extras.getCharSequence(Notification.EXTRA_BIG_TEXT)?.toString().orEmpty()
        val body = bigText.ifBlank { extras.getCharSequence(Notification.EXTRA_TEXT)?.toString().orEmpty() }
        if (body.isBlank()) return
        val parsed = BankNotificationParser.parse(sbn.packageName, title, body, sbn.postTime) ?: return
        val packageName = sbn.packageName
        val sourceKey = sbn.key
        val eventTime = notification.`when`.takeIf { it > 0 && it <= sbn.postTime + 60000L } ?: 0L
        val postedAt = sbn.postTime
        BankNotificationRuntime.worker.execute {
            try {
                val result = BankNotificationStore(applicationContext).capture(packageName, sourceKey, eventTime, postedAt, parsed)
                BankNotificationRuntime.error = ""
                if (result.full) {
                    BankNotificationRuntime.emit("status")
                    BankNotificationRuntime.notifyInbox(applicationContext, null, full = true)
                } else if (result.id != null) {
                    BankNotificationRuntime.emit(if (result.isNew) "captured" else "updated", result.id)
                    if (result.isNew) BankNotificationRuntime.notifyInbox(applicationContext, result.id)
                }
            } catch (_: Exception) {
                // Do not expose notification text or storage exception details in logs.
                BankNotificationRuntime.error = "Notifikasi belum tersimpan. Periksa ruang penyimpanan dan notifikasi bank asli."
                BankNotificationRuntime.emit("status")
                BankNotificationRuntime.notifyInbox(applicationContext, null, storageError = true)
            }
        }
    }
}
