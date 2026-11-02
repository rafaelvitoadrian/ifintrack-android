package com.vito.ifintract

import org.junit.Assert.*
import org.junit.Test
import java.text.SimpleDateFormat
import java.util.Locale

class BankNotificationTest {
    private val octo = "id.co.cimbniaga.mobile.android"
    private val bca = "com.bca.mybca.omni.android"
    private val posted = SimpleDateFormat("yyyy-MM-dd HH:mm", Locale.ROOT).parse("2026-10-27 12:24")!!.time
    @Test fun octoReferenceExtractsPrincipalFeeDescriptionAndBankTime() {
        val parsed = BankNotificationParser.parse(octo, "Transaction Information",
            "OCTO App 27Oct26 12:24 Ref 000131260188 Purchase with QR, MAS BABO IDR 295,000.00 Adm IDR 0.00SUCCESS", posted)!!
        assertEquals(295000.0, parsed.amount, 0.001)
        assertEquals(0.0, parsed.fee, 0.001)
        assertEquals("000131260188", parsed.reference)
        assertEquals(posted, parsed.occurredAt)
        assertEquals("expense", parsed.direction)
        assertTrue(parsed.description.contains("MAS BABO"))
        assertFalse(parsed.description.contains("000131260188"))
    }
    @Test fun bothMyBcaReferenceExamplesParse() {
        for ((body, amount) in listOf("You spent IDR 45,000.00 at Groceries." to 45000.0,
            "You spent IDR 31,000.00 at Food & Beverage." to 31000.0)) {
            val parsed = BankNotificationParser.parse(bca, "Financial Diary", body, posted)!!
            assertEquals(amount, parsed.amount, 0.001)
            assertEquals("expense", parsed.direction)
            assertTrue(parsed.description.contains("at"))
        }
    }
    @Test fun localizedCurrencyAndSeparateFees() {
        val parsed = BankNotificationParser.parse(octo, "Transaksi berhasil",
            "Transfer keluar Rp 1.250.000,50 biaya admin Rp 2.500,00", posted)!!
        assertEquals(1250000.50, parsed.amount, 0.001)
        assertEquals(2500.0, parsed.fee, 0.001)
        assertEquals("expense", parsed.direction)
    }
    @Test fun incomingAndAmbiguousTransfers() {
        assertEquals("income", BankNotificationParser.parse(bca, "Transaksi", "Dana masuk IDR 500,000.00 diterima dari CONTOH", posted)!!.direction)
        assertEquals("unknown", BankNotificationParser.parse(octo, "Transaction Information", "Transfer IDR 100,000.00 SUCCESS", posted)!!.direction)
    }
    @Test fun unknownAppsSecretsPromosFailuresAndZeroAreIgnored() {
        assertNull(BankNotificationParser.parse("other.app", "Transaction", "You spent IDR 500.00", posted))
        for (text in listOf("OTP 123456 transfer IDR 100.00", "Promo transfer Rp 10.000", "Transfer failed IDR 50.00", "Transfer pending Rp 200.00", "Transfer IDR 0.00")) {
            assertNull(BankNotificationParser.parse(bca, "Notification", text, posted))
        }
    }
    @Test fun currencyFormatsRetainCents() {
        for (raw in listOf("295,000.00", "295.000,00", "295000", "295.000"))
            assertEquals(295000.0, BankNotificationParser.parseMoney(raw)!!, 0.001)
        assertEquals(0.50, BankNotificationParser.parseMoney("0,50")!!, 0.001)
        assertNull(BankNotificationParser.parseMoney("NaN"))
    }
    private fun identity(ref: String? = null, key: String = "source", event: Long = 1000L,
        received: Long = 1100L, hash: String = "body", amount: Double = 45000.0) =
        BankNotificationDedup.Identity("myBCA", ref, amount, hash, key, event, received)
    @Test fun duplicateReferenceIsStrongAcrossChangedNotificationIds() {
        assertTrue(BankNotificationDedup.exact(identity(ref="BANK001"), identity(ref="BANK001", key="new", hash="expanded")))
        assertFalse(BankNotificationDedup.exact(identity(ref="BANK001"), identity(ref="BANK002", key="new")))
    }
    @Test fun repeatedUpdatesDeduplicateButGenuineEqualPaymentsRemain() {
        assertTrue(BankNotificationDedup.exact(identity(), identity(received=5000)))
        assertFalse(BankNotificationDedup.exact(identity(), identity(event=2000)))
        assertFalse(BankNotificationDedup.exact(identity(), identity(key="different")))
        assertTrue(BankNotificationDedup.possible(identity(), identity(key="different")))
    }
    @Test fun noTimestampFallbackIsBriefAndDoesNotCollapseLaterRepeats() {
        assertTrue(BankNotificationDedup.exact(identity(event=0), identity(event=0,received=2000)))
        assertFalse(BankNotificationDedup.exact(identity(event=0), identity(event=0,received=10000)))
    }
}
