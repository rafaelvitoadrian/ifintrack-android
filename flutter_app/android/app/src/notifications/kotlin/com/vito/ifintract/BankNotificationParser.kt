package com.vito.ifintract

import java.math.BigDecimal
import java.security.MessageDigest
import java.text.SimpleDateFormat
import java.util.Locale

/** Deterministic, on-device extraction. Unknown direction always needs human selection. */
object BankNotificationParser {
    val packages = mapOf(
        "id.co.cimbniaga.mobile.android" to "OCTO",
        "com.bca.mybca.omni.android" to "myBCA",
        "com.bca" to "BCA mobile",
    )

    data class Parsed(
        val bank: String, val amount: Double, val fee: Double, val description: String,
        val reference: String?, val occurredAt: Long, val direction: String, val contentHash: String,
    )

    private val money = Regex("(?i)\\b(?:IDR|Rp)\\.?\\s*([0-9][0-9.,]*)")
    private val excluded = Regex("(?i)\\b(otp|one[- ]time|verification|verifikasi|password|passcode|pin|login|log[ -]?in|aktivasi|activation|promo|cashback|diskon|discount|voucher|penawaran|gagal|failed|ditolak|declined|pending|menunggu)\\b")
    private val transaction = Regex("(?i)\\b(transaction|transaksi|spent|purchase|transfer|diterima|received|credited|debited|pembayaran|pembelian|penerimaan|dana masuk|uang masuk|penarikan|withdrawal)\\b")
    private val reference = Regex("(?i)\\b(?:ref(?:erence|erensi)?|no\\.?\\s*ref(?:erensi)?)\\s*[:#.-]?\\s*([A-Z0-9][A-Z0-9/-]{5,63})\\b")
    private val date = Regex("(?i)\\b([0-3]?\\d[A-Z]{3}\\d{2,4}\\s+[0-2]\\d:[0-5]\\d)\\b")

    fun parse(packageName: String, title: String, body: String, postedAt: Long): Parsed? {
        val bank = packages[packageName] ?: return null
        // Never retain a full notification payload: only the projected transaction fields leave here.
        val text = normalize("$title $body").take(4096)
        if (excluded.containsMatchIn(text) || !transaction.containsMatchIn(text)) return null
        val amounts = money.findAll(text).toList()
        val main = amounts.firstOrNull { match ->
            !Regex("(?i)(?:adm(?:in)?|fee|biaya(?:\\s+admin)?)\\s*$")
                .containsMatchIn(text.substring(0, match.range.first).takeLast(24))
        } ?: return null
        val amount = parseMoney(main.groupValues[1]) ?: return null
        if (amount <= 0 || amount > 1_000_000_000_000_000.0) return null
        val fee = amounts.firstOrNull { match ->
            Regex("(?i)(?:adm(?:in)?|fee|biaya(?:\\s+admin)?)\\s*$")
                .containsMatchIn(text.substring(0, match.range.first).takeLast(24))
        }?.let { parseMoney(it.groupValues[1]) } ?: 0.0
        val direction = when {
            Regex("(?i)\\b(received|credited|diterima|penerimaan|dana masuk|uang masuk|transfer masuk|kredit masuk)\\b").containsMatchIn(text) -> "income"
            Regex("(?i)\\b(spent|purchase|debited|pembayaran|pembelian|penarikan|withdrawal|transfer keluar|transfer to|transfer ke|sent to|mengirim)\\b").containsMatchIn(text) -> "expense"
            else -> "unknown"
        }
        val ref = reference.find(text)?.groupValues?.get(1)?.uppercase(Locale.ROOT)
        var occurredAt = postedAt
        date.find(text)?.groupValues?.get(1)?.let { raw ->
            try {
                val pattern = if (raw.substringBefore(' ').length > 7) "ddMMMyyyy HH:mm" else "ddMMMyy HH:mm"
                val parsed = SimpleDateFormat(pattern, Locale.ENGLISH).apply { isLenient = false }.parse(raw)
                // Reject corrupt or wildly stale timestamps, without changing the original receive time.
                if (parsed != null && kotlin.math.abs(parsed.time - postedAt) <= 366L * 86400000L) occurredAt = parsed.time
            } catch (_: Exception) { /* use received timestamp */ }
        }
        var description = normalize(body).take(2048)
        description = description.replace(Regex("(?i)^OCTO(?: Mobile)?(?: App)?\\s*"), "")
        description = description.replace(date, "")
        description = description.replace(reference, "")
        description = description.replace(Regex("(?i)(?:Adm(?:in)?|fee|biaya(?:\\s+admin)?)\\s*(?:IDR|Rp)\\.?\\s*[0-9][0-9.,]*"), "")
        description = description.replace(money, "")
        description = description.replace(Regex("(?i)\\b(SUCCESS|successful|berhasil)\\b"), "")
        description = normalize(description).trim(' ', ',', '.', ':', '-').take(400)
        if (description.isBlank()) description = bank + " · " + title.take(100)
        return Parsed(bank, amount, fee, description, ref, occurredAt, direction, sha256(text))
    }

    fun normalize(value: String) = value.replace(Regex("\\s+"), " ").trim()

    fun parseMoney(value: String): Double? {
        val trimmed = value.trimEnd('.', ',')
        if (!Regex("[0-9]+(?:[.,][0-9]+)*").matches(trimmed)) return null
        val lastDot = trimmed.lastIndexOf('.')
        val lastComma = trimmed.lastIndexOf(',')
        val last = maxOf(lastDot, lastComma)
        val decimals = last >= 0 && trimmed.length - last - 1 in 1..2
        val normalized = if (decimals) {
            trimmed.substring(0, last).replace(".", "").replace(",", "") + "." + trimmed.substring(last + 1)
        } else trimmed.replace(".", "").replace(",", "")
        return try { BigDecimal(normalized).toDouble().takeIf { it.isFinite() } } catch (_: Exception) { null }
    }

    fun sha256(value: String): String = MessageDigest.getInstance("SHA-256")
        .digest(value.toByteArray(Charsets.UTF_8)).joinToString("") { "%02x".format(it) }
}
