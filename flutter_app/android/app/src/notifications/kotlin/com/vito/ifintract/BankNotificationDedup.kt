package com.vito.ifintract

/** Exact identities are suppressed. Merely similar transfers are flagged, never silently discarded. */
object BankNotificationDedup {
    data class Identity(val bank: String, val reference: String?, val amount: Double,
        val contentHash: String, val sourceKeyHash: String, val eventTime: Long, val receivedAt: Long)

    fun exact(a: Identity, b: Identity): Boolean {
        if (a.bank != b.bank) return false
        if (!a.reference.isNullOrBlank() && a.reference == b.reference && a.amount == b.amount) return true
        if (a.contentHash != b.contentHash) return false
        // when is the bank-supplied notification time; postTime alone changes on updates.
        if (a.sourceKeyHash == b.sourceKeyHash && a.eventTime > 0 && a.eventTime == b.eventTime) return true
        return a.sourceKeyHash == b.sourceKeyHash && a.eventTime == 0L && b.eventTime == 0L &&
            kotlin.math.abs(a.receivedAt - b.receivedAt) <= 3000L
    }

    fun possible(a: Identity, b: Identity): Boolean = a.bank == b.bank && a.amount == b.amount &&
        (a.contentHash == b.contentHash || a.sourceKeyHash == b.sourceKeyHash && a.eventTime == b.eventTime) &&
        kotlin.math.abs(a.receivedAt - b.receivedAt) <= 90000L
}
