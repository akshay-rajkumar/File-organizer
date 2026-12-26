package com.ordo.android

import android.Manifest
import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.media.MediaMetadataRetriever
import android.media.MediaScannerConnection
import android.media.ThumbnailUtils
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.os.StatFs
import android.provider.Settings
import android.util.Size
import android.webkit.MimeTypeMap
import androidx.core.content.FileProvider
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.withTimeoutOrNull
import java.io.File
import java.io.FileOutputStream
import java.security.MessageDigest
import java.util.concurrent.atomic.AtomicInteger
import kotlin.math.max
import kotlin.math.roundToInt

internal sealed class OpenFileOutcome {
    data object Opened : OpenFileOutcome()
    data class Error(val code: String, val message: String) : OpenFileOutcome()
}

internal class StorageOperations(private val context: Context) {

    fun hasAllFilesAccess(): Boolean {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            Environment.isExternalStorageManager()
        } else {
            val readGranted =
                context.checkSelfPermission(Manifest.permission.READ_EXTERNAL_STORAGE) ==
                    PackageManager.PERMISSION_GRANTED
            val writeGranted =
                context.checkSelfPermission(Manifest.permission.WRITE_EXTERNAL_STORAGE) ==
                    PackageManager.PERMISSION_GRANTED
            readGranted && writeGranted
        }
    }

    fun buildAllFilesAccessIntents(): List<Intent> {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.R) {
            return emptyList()
        }
        val packageIntent = Intent(
            Settings.ACTION_MANAGE_APP_ALL_FILES_ACCESS_PERMISSION,
            Uri.parse("package:${context.packageName}"),
        )
        val fallbackIntent = Intent(Settings.ACTION_MANAGE_ALL_FILES_ACCESS_PERMISSION)
        return listOf(packageIntent, fallbackIntent)
    }

    fun getStandardDirectories(): List<Map<String, Any>> {
        val rootDir = Environment.getExternalStorageDirectory() ?: File("/storage/emulated/0")
        val downloadsDir =
            Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_DOWNLOADS)
                ?: File(rootDir, "Download")
        val documentsDir =
            Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_DOCUMENTS)
                ?: File(rootDir, "Documents")
        val picturesDir =
            Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_PICTURES)
                ?: File(rootDir, "Pictures")

        val entries = listOf(
            Triple("downloads", "Downloads", downloadsDir),
            Triple("documents", "Documents", documentsDir),
            Triple("pictures", "Pictures", picturesDir),
            Triple("root", "Root", rootDir),
        )

        return entries.map { (id, name, dir) ->
            mapOf(
                "id" to id,
                "name" to name,
                "path" to dir.absolutePath,
                "exists" to dir.exists(),
            )
        }
    }

    suspend fun scanMediaFiles(paths: List<String>): Int {
        val cleanPaths = paths.map { it.trim() }.filter { it.isNotEmpty() }.distinct()
        if (cleanPaths.isEmpty()) return 0

        val done = CompletableDeferred<Int>()
        val remaining = AtomicInteger(cleanPaths.size)
        MediaScannerConnection.scanFile(
            context,
            cleanPaths.toTypedArray(),
            null,
        ) { _, _ ->
            if (remaining.decrementAndGet() <= 0 && !done.isCompleted) {
                done.complete(cleanPaths.size)
            }
        }
        return withTimeoutOrNull(400L) { done.await() } ?: cleanPaths.size
    }

    fun getStorageStats(): Map<String, Long> {
        val rootDir = Environment.getExternalStorageDirectory() ?: File("/storage/emulated/0")
        val stat = StatFs(rootDir.absolutePath)
        val totalBytes = stat.totalBytes.coerceAtLeast(0L)
        val availableBytes = stat.availableBytes.coerceAtLeast(0L)
        val usedBytes = (totalBytes - availableBytes).coerceAtLeast(0L)
        return mapOf(
            "totalBytes" to totalBytes,
            "availableBytes" to availableBytes,
            "usedBytes" to usedBytes,
        )
    }

    fun buildSystemStorageSettingsIntents(): List<Intent> {
        return listOf(
            Intent(Settings.ACTION_INTERNAL_STORAGE_SETTINGS),
            Intent(Settings.ACTION_SETTINGS),
        )
    }

    fun openFileWith(path: String, mimeType: String?): OpenFileOutcome {
        val file = File(path)
        if (!file.exists() || !file.isFile) {
            return OpenFileOutcome.Error("FILE_NOT_FOUND", "File no longer exists.")
        }
        val authority = "${context.packageName}.fileprovider"
        val contentUri = try {
            FileProvider.getUriForFile(context, authority, file)
        } catch (e: IllegalArgumentException) {
            return OpenFileOutcome.Error(
                "URI_UNSUPPORTED",
                "Cannot share this path securely: ${e.message}",
            )
        }

        val resolvedMime = mimeType?.trim()?.takeIf { it.isNotEmpty() }
            ?: inferMimeType(file.name)
            ?: "*/*"

        val viewIntent = Intent(Intent.ACTION_VIEW).apply {
            setDataAndType(contentUri, resolvedMime)
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        }
        val chooser = Intent.createChooser(viewIntent, "Open with").apply {
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        }

        return try {
            context.startActivity(chooser)
            OpenFileOutcome.Opened
        } catch (_: ActivityNotFoundException) {
            OpenFileOutcome.Error(
                "NO_APP_FOUND",
                "No app installed to open this file",
            )
        } catch (e: Exception) {
            OpenFileOutcome.Error(
                "OPEN_FAILED",
                e.message ?: "Could not open file",
            )
        }
    }

    fun getVideoThumbnail(path: String, maxSize: Int = 320): Map<String, Any>? {
        val file = File(path)
        if (!file.exists() || !file.isFile) return null
        val boundedMax = maxSize.coerceIn(64, 1024)

        val cacheDir = File(context.cacheDir, "ordo_vthumbs")
        if (!cacheDir.exists()) {
            cacheDir.mkdirs()
        }
        val cacheKey = sha256Hex("${file.absolutePath}|${file.lastModified()}|${file.length()}|$boundedMax")
            .take(32)
        val thumbFile = File(cacheDir, "$cacheKey.jpg")
        val durationSidecar = File(cacheDir, "$cacheKey.dur")

        if (thumbFile.exists() && thumbFile.length() > 0L) {
            val cachedDuration = try {
                if (durationSidecar.exists()) {
                    durationSidecar.readText().trim().toLongOrNull() ?: 0L
                } else {
                    0L
                }
            } catch (_: Exception) {
                0L
            }
            return mapOf(
                "thumbPath" to thumbFile.absolutePath,
                "durationMs" to cachedDuration,
            )
        }

        var durationMs = 0L
        val retriever = MediaMetadataRetriever()
        var fallbackBitmap: Bitmap? = null
        try {
            retriever.setDataSource(file.absolutePath)
            val durStr = retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_DURATION)
            durationMs = durStr?.toLongOrNull()?.coerceAtLeast(0L) ?: 0L
            if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) {
                fallbackBitmap = retriever.getFrameAtTime(1_000_000L, MediaMetadataRetriever.OPTION_CLOSEST_SYNC)
                    ?: retriever.getFrameAtTime(-1L)
            }
        } catch (_: Throwable) {
            durationMs = 0L
        } finally {
            try {
                retriever.release()
            } catch (_: Throwable) {
            }
        }

        var bitmap: Bitmap? = null
        try {
            bitmap = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                ThumbnailUtils.createVideoThumbnail(
                    file,
                    Size(boundedMax, boundedMax),
                    null,
                )
            } else {
                fallbackBitmap?.let { scaleDownBitmap(it, boundedMax) }
            }
            val finalBitmap = bitmap ?: return null
            FileOutputStream(thumbFile).use { fos ->
                finalBitmap.compress(Bitmap.CompressFormat.JPEG, 75, fos)
            }
            try {
                durationSidecar.writeText(durationMs.toString())
            } catch (_: Exception) {
            }
            return mapOf(
                "thumbPath" to thumbFile.absolutePath,
                "durationMs" to durationMs,
            )
        } catch (_: Throwable) {
            if (thumbFile.exists()) {
                thumbFile.delete()
            }
            return null
        } finally {
            if (fallbackBitmap != null && fallbackBitmap !== bitmap && !fallbackBitmap.isRecycled) {
                fallbackBitmap.recycle()
            }
            if (bitmap != null && !bitmap.isRecycled) {
                bitmap.recycle()
            }
        }
    }

    private fun scaleDownBitmap(source: Bitmap, maxDim: Int): Bitmap {
        val w = source.width
        val h = source.height
        if (w <= maxDim && h <= maxDim) return source
        val ratio = maxDim.toFloat() / max(w, h).toFloat()
        val targetW = (w * ratio).roundToInt().coerceAtLeast(1)
        val targetH = (h * ratio).roundToInt().coerceAtLeast(1)
        return Bitmap.createScaledBitmap(source, targetW, targetH, true)
    }

    private fun inferMimeType(fileName: String): String? {
        val dot = fileName.lastIndexOf('.')
        if (dot <= 0 || dot >= fileName.length - 1) return null
        val ext = fileName.substring(dot + 1).lowercase()
        return MimeTypeMap.getSingleton().getMimeTypeFromExtension(ext)
    }

    private fun sha256Hex(raw: String): String {
        val digest = MessageDigest.getInstance("SHA-256").digest(raw.toByteArray(Charsets.UTF_8))
        return digest.joinToString("") { "%02x".format(it) }
    }
}
