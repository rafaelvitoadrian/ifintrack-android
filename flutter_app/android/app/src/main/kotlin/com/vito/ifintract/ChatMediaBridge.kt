package com.vito.ifintract

import android.app.Activity
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Color
import android.graphics.Canvas
import android.graphics.Matrix
import android.media.ExifInterface
import android.graphics.pdf.PdfRenderer
import android.os.Handler
import android.os.Looper
import android.os.ParcelFileDescriptor
import android.provider.OpenableColumns
import android.speech.RecognizerIntent
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.io.File
import java.util.concurrent.Executors
import java.util.UUID
import kotlin.math.min
import kotlin.math.sqrt

class ChatMediaBridge(private val activity: Activity, messenger: BinaryMessenger) {
    private val channel = MethodChannel(messenger, "ifintract/chat_media")
    private val worker = Executors.newSingleThreadExecutor()
    private val main = Handler(Looper.getMainLooper())
    private val documents = File(activity.cacheDir, "chat-documents").apply { mkdirs() }
    private var pending: MethodChannel.Result? = null
    private val pdfs = mutableMapOf<String, File>()
    private var closed = false
    init {
        worker.execute { documents.listFiles()?.forEach { it.delete() } }
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "capabilities" -> result.success(mapOf("files" to true, "speech" to (Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH).resolveActivity(activity.packageManager) != null)))
                "pick", "dictate" -> {
                    if (pending != null) result.error("busy", "Pemilih file atau dikte masih terbuka.", null)
                    else try {
                        val intent = if (call.method == "pick") Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                            addCategory(Intent.CATEGORY_OPENABLE)
                            type = "*/*"
                            putExtra(Intent.EXTRA_MIME_TYPES, arrayOf("application/pdf", "image/jpeg", "image/png"))
                        } else Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH).apply {
                            putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL, RecognizerIntent.LANGUAGE_MODEL_FREE_FORM)
                            putExtra(RecognizerIntent.EXTRA_LANGUAGE, call.argument<String>("language") ?: "id-ID")
                            putExtra(RecognizerIntent.EXTRA_PROMPT, "Dikte pesan. Periksa teks sebelum mengirim.")
                        }
                        pending = result
                        activity.startActivityForResult(intent, if (call.method == "pick") 7351 else 7352)
                    } catch (_: Exception) { pending = null; result.error("unavailable", "Pemilih file atau dikte tidak tersedia pada perangkat ini.", null) }
                }
                "renderPage" -> background(result) {
                    val page = call.argument<Int>("page") ?: 0
                    val file = pdfs[call.argument<String>("cacheId").orEmpty()] ?: error("Pilih ulang PDF untuk membaca halaman scan.")
                    require(page in 1..10) { "Halaman PDF tidak valid." }
                    ParcelFileDescriptor.open(file, ParcelFileDescriptor.MODE_READ_ONLY).use { descriptor ->
                        PdfRenderer(descriptor).use { renderer ->
                            require(page <= renderer.pageCount) { "Halaman PDF tidak tersedia." }
                            renderer.openPage(page - 1).use { source ->
                                val scale = min(1600.0 / maxOf(source.width, source.height), sqrt(1800000.0 / (source.width.toDouble() * source.height)))
                                val bitmap = Bitmap.createBitmap(maxOf(1, (source.width * scale).toInt()), maxOf(1, (source.height * scale).toInt()), Bitmap.Config.ARGB_8888)
                                try { bitmap.eraseColor(Color.WHITE); source.render(bitmap, null, null, PdfRenderer.Page.RENDER_MODE_FOR_DISPLAY); jpeg(bitmap) }
                                finally { bitmap.recycle() }
                            }
                        }
                    }
                }
                "release" -> background(result) { pdfs.remove(call.argument<String>("cacheId").orEmpty())?.delete(); null }
                else -> result.notImplemented()
            }
        }
    }
    private fun background(result: MethodChannel.Result, task: () -> Any?) {
        worker.execute {
            try { val value = task(); main.post { if (!closed) result.success(value) } }
            catch (error: Exception) { main.post { if (!closed) result.error("file_error", if (error is IllegalArgumentException || error is IllegalStateException) error.message else "File rusak atau tidak dapat dibaca. Pilih PDF, JPG, atau PNG yang valid.", null) } }
        }
    }
    fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?): Boolean {
        if (requestCode !in 7351..7352) return false
        val result = pending ?: return true
        pending = null
        if (resultCode != Activity.RESULT_OK) { result.success(null); return true }
        if (requestCode == 7352) { result.success(data?.getStringArrayListExtra(RecognizerIntent.EXTRA_RESULTS)?.firstOrNull()); return true }
        val uri = data?.data
        if (uri == null) { result.success(null); return true }
        background(result) {
            require(uri.scheme == "content") { "Pilih lampiran melalui pemilih dokumen Android." }
            var name = ""
            activity.contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use { cursor ->
                if (cursor.moveToFirst()) name = cursor.getString(0).orEmpty()
            }
            require(name.length in 1..120 && name == name.trim() && !name.startsWith(".") && Regex("^[\\p{L}\\p{N}_()\\[\\] .-]+$").matches(name)) { "Gunakan nama file sederhana, maksimal 120 karakter." }
            require(!Regex("\\.(exe|com|cmd|bat|js|mjs|vbs|ps1|sh|php[0-9]?|phtml|html?|svg|jar|scr|msi|zip|rar|7z)\\.", RegexOption.IGNORE_CASE).containsMatchIn(name)) { "Ekstensi file tidak diizinkan." }
            val type = when(name.substringAfterLast('.').lowercase()) { "pdf" -> "application/pdf"; "jpg", "jpeg" -> "image/jpeg"; "png" -> "image/png"; else -> error("Pilih PDF, JPG, JPEG, atau PNG.") }
            val bytes = activity.contentResolver.openInputStream(uri)?.use { input ->
                val output = ByteArrayOutputStream()
                val buffer = ByteArray(8192)
                while (true) { val count = input.read(buffer); if (count < 0) break; require(output.size() + count <= 5 * 1024 * 1024) { "Ukuran file maksimal 5 MB." }; output.write(buffer, 0, count) }
                output.toByteArray()
            } ?: error("File tidak dapat dibuka.")
            require(bytes.isNotEmpty()) { "File kosong. Pilih file yang berisi data." }
            if (type == "application/pdf") {
                require(bytes.take(5).toByteArray().contentEquals("%PDF-".toByteArray())) { "Isi file tidak cocok dengan PDF." }
                val file = File.createTempFile("chat-", ".pdf", documents)
                try {
                    file.writeBytes(bytes)
                    ParcelFileDescriptor.open(file, ParcelFileDescriptor.MODE_READ_ONLY).use { descriptor -> PdfRenderer(descriptor).use { require(it.pageCount in 1..10) { "PDF maksimal 10 halaman." } } }
                } catch (error: Exception) { file.delete(); throw error }
                val cacheId = UUID.randomUUID().toString()
                pdfs[cacheId] = file
                mapOf("name" to name, "mediaType" to type, "bytes" to bytes, "cacheId" to cacheId)
            } else {
                val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
                BitmapFactory.decodeByteArray(bytes, 0, bytes.size, bounds)
                require(bounds.outMimeType == type && bounds.outWidth in 1..12000 && bounds.outHeight in 1..12000 && bounds.outWidth.toLong() * bounds.outHeight <= 32000000) { "Foto harus valid dan maksimal 32 megapiksel." }
                var sample = 1
                while (maxOf(bounds.outWidth, bounds.outHeight) / sample > 3200) sample *= 2
                val bitmap = BitmapFactory.decodeByteArray(bytes, 0, bytes.size, BitmapFactory.Options().apply { inSampleSize = sample }) ?: error("Foto tidak dapat dibaca.")
                val scale = min(1.0, min(1600.0 / maxOf(bitmap.width, bitmap.height), sqrt(1800000.0 / (bitmap.width.toDouble() * bitmap.height))))
                val resized = Bitmap.createScaledBitmap(bitmap, maxOf(1,(bitmap.width * scale).toInt()), maxOf(1,(bitmap.height * scale).toInt()), true)
                var oriented = resized
                try {
                    if (type == "image/jpeg") {
                        val temporary = File.createTempFile("chat-photo-", ".jpg", documents)
                        val orientation = try { temporary.writeBytes(bytes); ExifInterface(temporary.absolutePath).getAttributeInt(ExifInterface.TAG_ORIENTATION, ExifInterface.ORIENTATION_NORMAL) }
                            catch (_: Exception) { ExifInterface.ORIENTATION_NORMAL }
                            finally { temporary.delete() }
                        val matrix = Matrix()
                        when (orientation) {
                            2 -> matrix.setScale(-1f, 1f)
                            3 -> matrix.setRotate(180f)
                            4 -> matrix.setScale(1f, -1f)
                            5 -> { matrix.setRotate(90f); matrix.postScale(-1f, 1f) }
                            6 -> matrix.setRotate(90f)
                            7 -> { matrix.setRotate(-90f); matrix.postScale(-1f, 1f) }
                            8 -> matrix.setRotate(-90f)
                        }
                        if (!matrix.isIdentity) oriented = Bitmap.createBitmap(resized, 0, 0, resized.width, resized.height, matrix, true)
                    }
                    mapOf("name" to name.substringBeforeLast('.') + ".jpg", "mediaType" to "image/jpeg", "bytes" to jpeg(oriented))
                }
                finally { if (oriented !== resized) oriented.recycle(); if (resized !== bitmap) resized.recycle(); bitmap.recycle() }
            }
        }
        return true
    }
    private fun jpeg(bitmap: Bitmap): ByteArray = ByteArrayOutputStream().use { output ->
        val flattened = if (bitmap.hasAlpha()) Bitmap.createBitmap(bitmap.width, bitmap.height, Bitmap.Config.RGB_565).also {
            it.eraseColor(Color.WHITE); Canvas(it).drawBitmap(bitmap, 0f, 0f, null)
        } else bitmap
        try { require(flattened.compress(Bitmap.CompressFormat.JPEG, 90, output)) { "Gambar tidak dapat diproses." }; output.toByteArray() }
        finally { if (flattened !== bitmap) flattened.recycle() }
    }
    fun close() {
        closed = true; channel.setMethodCallHandler(null); pending = null
        worker.execute { pdfs.values.forEach { it.delete() }; pdfs.clear() }; worker.shutdown()
    }
}
