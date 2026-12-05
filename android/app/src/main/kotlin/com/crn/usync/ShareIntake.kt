package com.crn.usync

import android.content.ContentResolver
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Matrix
import android.media.ExifInterface
import android.net.Uri
import android.os.Build
import android.provider.OpenableColumns
import java.io.File
import java.io.FileOutputStream
import java.util.UUID

/// Turns what another app shared to Usync (text, photos, GIFs, audio) into plain files in the app's private
/// cache plus a text, ready to hand to Dart. Runs off the main thread.
///
/// Only `content://` addresses are read: another app could otherwise name a `file://` path inside Usync's own
/// private storage and have it staged for sending. Photos are shrunk the way the chat's photo picker does
/// (1600 px, JPEG 80); a GIF is kept exactly as it is so it still moves.
object ShareIntake {
    private const val MAX_PHOTO_EDGE = 1600
    private const val MAX_GIF_BYTES = 5L * 1024 * 1024
    private const val MAX_AUDIO_BYTES = 10L * 1024 * 1024
    private const val MAX_ITEMS = 10
    private const val DIR = "shared"

    fun isShare(intent: Intent?): Boolean =
        intent != null && (intent.action == Intent.ACTION_SEND || intent.action == Intent.ACTION_SEND_MULTIPLE)

    /// Files left over from earlier shares (never staged, or the app was killed): removed after a day.
    fun cleanUp(context: Context) {
        val dir = File(context.cacheDir, DIR)
        val cutoff = System.currentTimeMillis() - 24L * 60 * 60 * 1000
        dir.listFiles()?.forEach { if (it.lastModified() < cutoff) it.delete() }
    }

    fun read(context: Context, intent: Intent): Map<String, Any?> {
        val text = intent.getStringExtra(Intent.EXTRA_TEXT)
        val uris = ArrayList<Uri>()
        if (intent.action == Intent.ACTION_SEND_MULTIPLE) {
            uris.addAll(streamList(intent))
        } else {
            stream(intent)?.let { uris.add(it) }
        }
        val dir = File(context.cacheDir, DIR).apply { mkdirs() }
        val files = ArrayList<Map<String, Any?>>()
        var skipped = 0
        for (uri in uris) {
            if (files.size >= MAX_ITEMS) { skipped++; continue }
            val item = try { copy(context, uri, dir) } catch (e: Exception) { null }
            if (item == null) skipped++ else files.add(item)
        }
        return mapOf("text" to text, "files" to files, "skipped" to skipped)
    }

    @Suppress("DEPRECATION")
    private fun stream(intent: Intent): Uri? =
        if (Build.VERSION.SDK_INT >= 33) intent.getParcelableExtra(Intent.EXTRA_STREAM, Uri::class.java)
        else intent.getParcelableExtra(Intent.EXTRA_STREAM) as? Uri

    @Suppress("DEPRECATION")
    private fun streamList(intent: Intent): List<Uri> =
        (if (Build.VERSION.SDK_INT >= 33) intent.getParcelableArrayListExtra(Intent.EXTRA_STREAM, Uri::class.java)
        else intent.getParcelableArrayListExtra<Uri>(Intent.EXTRA_STREAM)) ?: emptyList()

    private fun copy(context: Context, uri: Uri, dir: File): Map<String, Any?>? {
        if (uri.scheme != ContentResolver.SCHEME_CONTENT) return null
        val resolver = context.contentResolver
        val mime = resolver.getType(uri) ?: return null
        val name = displayName(resolver, uri)
        return when {
            mime.startsWith("image/") -> image(resolver, uri, dir, name)
            mime.startsWith("audio/") -> audio(resolver, uri, dir, mime, name)
            else -> null
        }
    }

    private fun image(resolver: ContentResolver, uri: Uri, dir: File, name: String?): Map<String, Any?>? {
        val head = ByteArray(6)
        val read = resolver.openInputStream(uri)?.use { it.read(head) } ?: return null
        if (read == 6 && String(head, Charsets.ISO_8859_1).let { it == "GIF87a" || it == "GIF89a" }) {
            val out = File(dir, "${UUID.randomUUID()}.gif")
            resolver.openInputStream(uri)?.use { input ->
                FileOutputStream(out).use { copyLimited(input, it, MAX_GIF_BYTES) ?: run { out.delete(); return null } }
            } ?: return null
            return item(out, "image/gif", name)
        }
        val bitmap = decodeScaled(resolver, uri) ?: return null
        val out = File(dir, "${UUID.randomUUID()}.jpg")
        FileOutputStream(out).use { bitmap.compress(Bitmap.CompressFormat.JPEG, 80, it) }
        bitmap.recycle()
        return item(out, "image/jpeg", name)
    }

    private fun decodeScaled(resolver: ContentResolver, uri: Uri): Bitmap? {
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        resolver.openInputStream(uri)?.use { BitmapFactory.decodeStream(it, null, bounds) }
        if (bounds.outWidth <= 0 || bounds.outHeight <= 0) return null
        var sample = 1
        while (maxOf(bounds.outWidth, bounds.outHeight) / (sample * 2) >= MAX_PHOTO_EDGE) sample *= 2
        val opts = BitmapFactory.Options().apply { inSampleSize = sample }
        var bitmap = resolver.openInputStream(uri)?.use { BitmapFactory.decodeStream(it, null, opts) } ?: return null
        val longest = maxOf(bitmap.width, bitmap.height)
        val scale = if (longest > MAX_PHOTO_EDGE) MAX_PHOTO_EDGE.toFloat() / longest else 1f
        val matrix = Matrix()
        if (scale < 1f) matrix.postScale(scale, scale)
        // A phone photo stores its rotation separately: apply it, or the picture arrives sideways.
        val orientation = try {
            resolver.openInputStream(uri)?.use {
                ExifInterface(it).getAttributeInt(ExifInterface.TAG_ORIENTATION, ExifInterface.ORIENTATION_NORMAL)
            } ?: ExifInterface.ORIENTATION_NORMAL
        } catch (e: Exception) { ExifInterface.ORIENTATION_NORMAL }
        when (orientation) {
            ExifInterface.ORIENTATION_ROTATE_90 -> matrix.postRotate(90f)
            ExifInterface.ORIENTATION_ROTATE_180 -> matrix.postRotate(180f)
            ExifInterface.ORIENTATION_ROTATE_270 -> matrix.postRotate(270f)
            ExifInterface.ORIENTATION_FLIP_HORIZONTAL -> matrix.postScale(-1f, 1f)
            ExifInterface.ORIENTATION_FLIP_VERTICAL -> matrix.postScale(1f, -1f)
        }
        if (!matrix.isIdentity) {
            val adjusted = Bitmap.createBitmap(bitmap, 0, 0, bitmap.width, bitmap.height, matrix, true)
            if (adjusted !== bitmap) bitmap.recycle()
            bitmap = adjusted
        }
        return bitmap
    }

    private fun audio(resolver: ContentResolver, uri: Uri, dir: File, mime: String, name: String?): Map<String, Any?>? {
        val ext = when {
            mime.contains("mpeg") || mime.contains("mp3") -> "mp3"
            mime.contains("ogg") || mime.contains("opus") -> "ogg"
            mime.contains("wav") -> "wav"
            mime.contains("aac") -> "aac"
            else -> "m4a"
        }
        val out = File(dir, "${UUID.randomUUID()}.$ext")
        resolver.openInputStream(uri)?.use { input ->
            FileOutputStream(out).use { copyLimited(input, it, MAX_AUDIO_BYTES) ?: run { out.delete(); return null } }
        } ?: return null
        return item(out, mime, name)
    }

    /// Copies at most [limit] bytes; null (nothing usable) if the source is bigger.
    private fun copyLimited(input: java.io.InputStream, output: java.io.OutputStream, limit: Long): Long? {
        val buffer = ByteArray(64 * 1024)
        var total = 0L
        while (true) {
            val n = input.read(buffer)
            if (n < 0) break
            total += n
            if (total > limit) return null
            output.write(buffer, 0, n)
        }
        return total
    }

    private fun item(file: File, mime: String, name: String?): Map<String, Any?> =
        mapOf("path" to file.absolutePath, "mime" to mime, "name" to name)

    private fun displayName(resolver: ContentResolver, uri: Uri): String? = try {
        resolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use {
            if (it.moveToFirst()) it.getString(0) else null
        }
    } catch (e: Exception) { null }
}
