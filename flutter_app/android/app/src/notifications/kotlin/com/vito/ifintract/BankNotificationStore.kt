package com.vito.ifintract

import android.content.Context
import android.os.Build
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.AtomicFile
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.security.KeyStore
import java.security.SecureRandom
import java.util.UUID
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec
import javax.crypto.spec.SecretKeySpec

/** Atomic encrypted journal in noBackupFilesDir. No token, bank credential or raw notification stored. */
class BankNotificationStore(private val context: Context) {
    private val file = AtomicFile(File(context.noBackupFilesDir, "bank-notification-queue.v1.enc"))
    private val softwareKey = AtomicFile(File(context.noBackupFilesDir, "bank-notification-key.v1"))
    private val alias = "ifintrack.bank.queue.v1"
    private val terminal = setOf("saved", "ignored")
    private fun exists() = file.baseFile.exists() || File(file.baseFile.path + ".bak").exists()

    private fun key(): SecretKey {
        if (softwareKey.baseFile.exists() || File(softwareKey.baseFile.path + ".bak").exists()) {
            val bytes = softwareKey.readFully()
            check(bytes.size == 32) { "Kunci antrean tidak valid. Data lama dipertahankan." }
            return SecretKeySpec(bytes, "AES")
        }
        check(Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) { "Fitur ini memerlukan Android 6 atau lebih baru." }
        val store = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
        (store.getKey(alias, null) as? SecretKey)?.let { return it }
        // Never create a replacement key for an existing journal: recovery must not erase pending work.
        check(!exists()) { "Kunci antrean tidak tersedia. Data lama dipertahankan." }
        return KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, "AndroidKeyStore").apply {
            init(KeyGenParameterSpec.Builder(alias, KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT)
                .setBlockModes(KeyProperties.BLOCK_MODE_GCM).setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                .setKeySize(256).build())
        }.generateKey()
    }

    private fun newSoftwareKey(): SecretKey {
        // A few Android emulators have a permanently broken Keystore. Only a NEW
        // journal may use a private software key; never replace a lost existing key.
        check(!exists()) { "Kunci antrean tidak tersedia. Data lama dipertahankan." }
        val bytes = ByteArray(32).also { SecureRandom().nextBytes(it) }
        var output: java.io.FileOutputStream? = null
        try {
            output = softwareKey.startWrite(); output.write(bytes); softwareKey.finishWrite(output)
            softwareKey.baseFile.setReadable(false, false); softwareKey.baseFile.setWritable(false, false)
            softwareKey.baseFile.setReadable(true, true); softwareKey.baseFile.setWritable(true, true)
        } catch (error: Exception) { if (output != null) softwareKey.failWrite(output); throw error }
        return SecretKeySpec(bytes, "AES")
    }

    private fun read(): JSONObject {
        if (!exists()) return JSONObject().put("enabled", false).put("owner", "")
            .put("entries", JSONArray()).put("seen", JSONArray())
        val bytes = file.readFully()
        check(bytes.size in 30..4_000_000 && bytes[0] == 1.toByte()) { "Antrean tidak dapat dibaca; data tetap disimpan." }
        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
        cipher.init(Cipher.DECRYPT_MODE, key(), GCMParameterSpec(128, bytes.copyOfRange(1, 13)))
        return JSONObject(String(cipher.doFinal(bytes.copyOfRange(13, bytes.size)), Charsets.UTF_8))
    }

    private fun write(state: JSONObject) {
        val plain = state.toString().toByteArray(Charsets.UTF_8)
        fun seal(secret: SecretKey): ByteArray {
            val cipher = Cipher.getInstance("AES/GCM/NoPadding")
            cipher.init(Cipher.ENCRYPT_MODE, secret)
            return byteArrayOf(1) + cipher.iv + cipher.doFinal(plain)
        }
        fun verify(bytes: ByteArray, secret: SecretKey) {
            val cipher = Cipher.getInstance("AES/GCM/NoPadding")
            cipher.init(Cipher.DECRYPT_MODE, secret, GCMParameterSpec(128, bytes.copyOfRange(1, 13)))
            check(cipher.doFinal(bytes.copyOfRange(13, bytes.size)).contentEquals(plain))
        }
        var encrypted: ByteArray
        try {
            val secret = key()
            encrypted = seal(secret)
            // Some emulators accept encryption but fail decryption. Verify both
            // operations before the FIRST durable journal is committed.
            if (!exists()) verify(encrypted, secret)
        }
        catch (error: Exception) {
            if (exists() || softwareKey.baseFile.exists()) throw error
            val secret = newSoftwareKey()
            encrypted = seal(secret)
            verify(encrypted, secret)
        }
        var output: java.io.FileOutputStream? = null
        try { output = file.startWrite(); output.write(encrypted); file.finishWrite(output) }
        catch (error: Exception) { if (output != null) file.failWrite(output); throw error }
    }

    @Synchronized fun stateSummary(owner: String): Map<String, Any?> {
        val state = read()
        return mapOf("enabled" to state.optBoolean("enabled"),
            "ownerMatches" to (owner.isNotBlank() && state.optString("owner") == owner),
            "queueFull" to state.optBoolean("queueFull"), "lastError" to state.optString("lastError"),
            "protection" to if (softwareKey.baseFile.exists()) "private_storage" else "android_keystore")
    }

    @Synchronized fun setEnabled(enabled: Boolean, owner: String) {
        if (!enabled && Build.VERSION.SDK_INT < 23 && !exists()) return
        require(!enabled || owner.isNotBlank()) { "Masuk terlebih dahulu untuk menangkap notifikasi." }
        require(owner.length <= 1024) { "Identitas tidak valid." }
        val state = read()
        if (enabled) {
            check(Build.VERSION.SDK_INT >= 23) { "Fitur ini memerlukan Android 6 atau lebih baru." }
            check(entries(state).count { it.optString("status") !in terminal } < 500) {
                "Antrean penuh. Selesaikan atau abaikan transaksi tertunda sebelum mengaktifkan lagi."
            }
        }
        if (enabled && (!state.optBoolean("enabled") || state.optString("owner") != owner)) {
            state.put("enabledAt", System.currentTimeMillis())
        }
        state.put("enabled", enabled).put("owner", owner)
        val previous = state.optJSONArray("enabledOwners") ?: JSONArray()
        val enabledOwners = (0 until previous.length()).map { previous.getString(it) }.toMutableSet()
        if (enabled) enabledOwners.add(owner) else enabledOwners.remove(owner)
        state.put("enabledOwners", JSONArray(enabledOwners.toList().takeLast(100)))
        if (enabled) state.put("queueFull", false).put("lastError", "")
        write(state)
    }

    @Synchronized fun syncOwner(owner: String) {
        require(owner.length <= 1024) { "Identitas tidak valid." }
        if (Build.VERSION.SDK_INT < 23 && !exists()) return
        val state = read()
        if (state.optString("owner") == owner) return
        val enabledOwners = state.optJSONArray("enabledOwners") ?: JSONArray()
        val optedIn = owner.isNotBlank() && (0 until enabledOwners.length()).any { enabledOwners.optString(it) == owner }
        state.put("owner", owner).put("enabled", optedIn && !state.optBoolean("queueFull"))
            .put("enabledAt", System.currentTimeMillis())
        write(state)
    }

    @Synchronized fun list(owner: String): List<Map<String, Any?>> {
        if (owner.isBlank()) return emptyList()
        return entries(read()).filter { it.optString("owner") == owner }.map(::publicMap).reversed()
    }

    data class Capture(val id: String?, val isNew: Boolean = false, val full: Boolean = false)

    @Synchronized fun capture(packageName: String, sourceKey: String, eventTime: Long, receivedAt: Long,
        parsed: BankNotificationParser.Parsed): Capture {
        val state = read()
        val owner = state.optString("owner")
        if (!state.optBoolean("enabled") || owner.isBlank() || receivedAt < state.optLong("enabledAt")) return Capture(null)
        val rows = entries(state).toMutableList()
        val identity = BankNotificationDedup.Identity(parsed.bank, parsed.reference, parsed.amount,
            parsed.contentHash, BankNotificationParser.sha256(sourceKey), eventTime, receivedAt)
        val exact = rows.firstOrNull { it.optString("owner") == owner && BankNotificationDedup.exact(identity(it), identity) }
        if (exact != null) {
            exact.put("duplicateCount", exact.optInt("duplicateCount") + 1).put("lastSeenAt", receivedAt)
            write(state)
            return Capture(exact.getString("id"))
        }
        val seen = state.optJSONArray("seen") ?: JSONArray()
        for (index in 0 until seen.length()) {
            val old = seen.getJSONObject(index)
            if (old.optString("owner") == owner && BankNotificationDedup.exact(identity(old), identity)) return Capture(null)
        }
        if (rows.count { it.optString("status") !in terminal } >= 500) {
            state.put("enabled", false).put("queueFull", true)
                .put("lastError", "Antrean penuh. Penangkapan dijeda; periksa notifikasi bank terbaru dan selesaikan antrean.")
            write(state)
            return Capture(null, full = true)
        }
        val possible = rows.lastOrNull { it.optString("owner") == owner && BankNotificationDedup.possible(identity(it), identity) }
        val id = UUID.randomUUID().toString()
        val row = JSONObject().put("id", id).put("owner", owner).put("packageName", packageName)
            .put("bank", parsed.bank).put("amount", parsed.amount).put("fee", parsed.fee)
            .put("description", parsed.description).put("direction", parsed.direction)
            .put("bankReference", parsed.reference ?: JSONObject.NULL).put("occurredAt", parsed.occurredAt)
            .put("receivedAt", receivedAt).put("eventTime", eventTime).put("updatedAt", receivedAt)
            .put("contentHash", identity.contentHash).put("sourceKeyHash", identity.sourceKeyHash)
            .put("status", "queued").put("attempts", 0).put("duplicateCount", 0).put("duplicateReviewed", false)
        if (possible != null) row.put("possibleDuplicateId", possible.getString("id"))
        rows.add(row)
        state.put("entries", JSONArray(rows))
        compact(state, receivedAt)
        write(state)
        return Capture(id, isNew = true)
    }

    @Synchronized fun update(owner: String, id: String, patch: Map<*, *>): Map<String, Any?> {
        require(owner.isNotBlank()) { "Sesi tidak tersedia." }
        val state = read()
        val row = entries(state).firstOrNull { it.optString("owner") == owner && it.optString("id") == id }
            ?: throw IllegalArgumentException("Transaksi tertunda tidak ditemukan untuk akun ini.")
        val status = patch["status"] as? String
        if (status != null) {
            require(status in setOf("queued", "saving", "uncertain", "saved", "ignored")) { "Status tidak valid." }
            check(row.optString("status") !in terminal || status == row.optString("status")) {
                "Transaksi sudah diselesaikan."
            }
        }
        val strings = setOf("accountId", "categoryId", "userDescription", "backendTransactionId", "lastError",
            "attemptedAccountId", "attemptedCategoryId", "attemptedDescription")
        val numbers = setOf("userAmount", "userDirection", "transactionDate", "attemptedAt", "attempts")
        for ((rawKey, value) in patch) {
            val name = rawKey as? String ?: continue
            when {
                name == "status" -> row.put(name, status)
                name in strings -> { require(value == null || value is String) { "Nilai $name tidak valid." }; row.put(name, (value as? String)?.take(2000) ?: JSONObject.NULL) }
                name in numbers -> { require(value == null || value is Number && value.toDouble().isFinite()) { "Nilai $name tidak valid." }; row.put(name, value ?: JSONObject.NULL) }
                name == "duplicateReviewed" -> { require(value is Boolean); row.put(name, value) }
            }
        }
        row.put("updatedAt", System.currentTimeMillis())
        compact(state, System.currentTimeMillis())
        write(state) // Must finish before Dart submits any backend write.
        return publicMap(row)
    }

    private fun compact(state: JSONObject, now: Long) {
        val rows = entries(state)
        val finished = rows.filter { it.optString("status") in terminal }.sortedByDescending { it.optLong("updatedAt") }
        val keep = finished.take(100).filter { now - it.optLong("updatedAt") < 30L * 86400000L }.map { it.getString("id") }.toSet()
        val removed = rows.filter { it.optString("status") in terminal && it.getString("id") !in keep }
        val oldSeen = state.optJSONArray("seen") ?: JSONArray()
        val tombstones = (0 until oldSeen.length()).map { oldSeen.getJSONObject(it) }.toMutableList()
        for (row in removed) {
            tombstones.add(JSONObject().put("owner", row.optString("owner")).put("bank", row.optString("bank"))
                .put("bankReference", row.opt("bankReference")).put("amount", row.optDouble("amount"))
                .put("contentHash", row.optString("contentHash")).put("sourceKeyHash", row.optString("sourceKeyHash"))
                .put("eventTime", row.optLong("eventTime")).put("receivedAt", row.optLong("receivedAt")))
        }
        state.put("seen", JSONArray(tombstones.filter { now - it.optLong("receivedAt") < 180L * 86400000L }.takeLast(2000)))
        state.put("entries", JSONArray(rows.filter { it !in removed }))
    }

    private fun entries(state: JSONObject): List<JSONObject> = state.optJSONArray("entries")?.let { array ->
        (0 until array.length()).map { array.getJSONObject(it) }
    } ?: emptyList()

    private fun identity(row: JSONObject) = BankNotificationDedup.Identity(row.optString("bank"),
        row.optString("bankReference").takeIf { it.isNotEmpty() && it != "null" }, row.optDouble("amount"),
        row.optString("contentHash"), row.optString("sourceKeyHash"), row.optLong("eventTime"), row.optLong("receivedAt"))

    private fun publicMap(row: JSONObject): Map<String, Any?> = row.keys().asSequence()
        .filter { it !in setOf("owner", "contentHash", "sourceKeyHash", "eventTime") }
        .associateWith { row.opt(it).takeUnless { value -> value == JSONObject.NULL } }
}
