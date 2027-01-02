package com.ordo.android

import android.Manifest
import android.app.ActivityManager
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
import android.os.storage.StorageManager
import android.provider.MediaStore
import android.provider.Settings
import android.util.Log
import android.util.Size
import android.webkit.MimeTypeMap
import androidx.core.content.ContextCompat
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

    companion object {
        private const val TAG = "OrdoStorageOps"
        private const val VULKAN_1_1_VERSION = 0x00401000
        private const val DEFAULT_THUMB_CACHE_CAP_BYTES = 50L * 1024L * 1024L
    }

    fun hasAllFilesAccess(): Boolean {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            Environment.isExternalStorageManager()
        } else {
            val readGranted =
                ContextCompat.checkSelfPermission(context, Manifest.permission.READ_EXTERNAL_STORAGE) ==
                    PackageManager.PERMISSION_GRANTED
            val writeGranted =
                ContextCompat.checkSelfPermission(context, Manifest.permission.WRITE_EXTERNAL_STORAGE) ==
                    PackageManager.PERMISSION_GRANTED
            val legacyMode = Environment.isExternalStorageLegacy()
            if (!legacyMode) {
                Log.w(TAG, "Android 10 running without legacy external storage access.")
            }
            readGranted && writeGranted && legacyMode
        }
    }

    fun getDevicePerformanceProfile(): Map<String, Any> {
        val am = context.getSystemService(Context.ACTIVITY_SERVICE) as? ActivityManager
        val memInfo = ActivityManager.MemoryInfo()
        am?.getMemoryInfo(memInfo)
        val totalRamMb = (memInfo.totalMem / (1024L * 1024L)).toInt().coerceAtLeast(0)
        val isLowRam = am?.isLowRamDevice ?: false
        val supportsVulkan11 = context.packageManager.hasSystemFeature(
            PackageManager.FEATURE_VULKAN_HARDWARE_VERSION,
            VULKAN_1_1_VERSION,
        )
        val sdkInt = Build.VERSION.SDK_INT
        val tier = when {
            isLowRam || totalRamMb in 1..4096 || !supportsVulkan11 -> "low"
            totalRamMb <= 6144 || sdkInt <= Build.VERSION_CODES.R -> "standard"
            else -> "high"
        }
        return mapOf(
            "sdkInt" to sdkInt,
            "totalRamMb" to totalRamMb,
            "isLowRamDevice" to isLowRam,
            "supportsVulkan11" to supportsVulkan11,
            "tier" to tier,
        )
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

    /**
     * Dual-path MediaStore + MediaScanner sync for moved files on Android 11+ FUSE:
     * 1) Deletes stale MediaStore rows at every oldPath that no longer exists on disk,
     *    preventing 0-byte ghost/corrupted thumbnails in Gallery and Files apps.
     * 2) Runs MediaScannerConnection.scanFile on both oldPath and newPath (with resolved MIME
     *    types for newPath) so moved files index immediately.
     */
    suspend fun notifyFilesMoved(moves: List<Pair<String, String>>): Int {
        if (moves.isEmpty()) return 0
        val pathsToScan = ArrayList<String>(moves.size * 2)
        val mimeTypesToScan = ArrayList<String?>(moves.size * 2)
        val filesUri = MediaStore.Files.getContentUri("external")

        for ((rawOld, rawNew) in moves) {
            val oldPath = rawOld.trim()
            val newPath = rawNew.trim()

            if (oldPath.isNotEmpty()) {
                val oldFile = File(oldPath)
                if (!oldFile.exists()) {
                    try {
                        @Suppress("DEPRECATION")
                        context.contentResolver.delete(
                            filesUri,
                            "${MediaStore.MediaColumns.DATA} = ?",
                            arrayOf(oldPath),
                        )
                    } catch (_: Throwable) {
                        // Best-effort OEM MediaStore cleanup; MediaScanner below also reconciles.
                    }
                    pathsToScan.add(oldPath)
                    mimeTypesToScan.add(null)
                }
            }

            if (newPath.isNotEmpty()) {
                val newFile = File(newPath)
                if (newFile.exists()) {
                    pathsToScan.add(newPath)
                    mimeTypesToScan.add(inferMimeType(newFile.name) ?: "*/*")
                }
            }
        }

        if (pathsToScan.isEmpty()) return 0
        val done = CompletableDeferred<Int>()
        val remaining = AtomicInteger(pathsToScan.size)
        MediaScannerConnection.scanFile(
            context,
            pathsToScan.toTypedArray(),
            mimeTypesToScan.toTypedArray(),
        ) { _, _ ->
            if (remaining.decrementAndGet() <= 0 && !done.isCompleted) {
                done.complete(pathsToScan.size)
            }
        }
        return withTimeoutOrNull(1200L) { done.await() } ?: pathsToScan.size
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

    /**
     * Enumerates accessible, currently mounted storage volumes (Internal storage,
     * SD card, and USB OTG drives when mounted and readable). Never emits phantom
     * or inaccessible volumes.
     */
    fun getStorageVolumes(): List<Map<String, Any>> {
        val volumes = mutableListOf<Map<String, Any>>()
        val seenPaths = mutableSetOf<String>()
        val sm = context.getSystemService(Context.STORAGE_SERVICE) as? StorageManager

        if (sm != null) {
            for (vol in sm.storageVolumes) {
                if (vol.state != Environment.MEDIA_MOUNTED) continue
                val volDir: File? = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                    vol.directory
                } else if (vol.isPrimary) {
                    Environment.getExternalStorageDirectory()
                } else {
                    resolveLegacyVolumeDir(vol.uuid)
                }
                if (volDir == null || !volDir.exists() || !volDir.isDirectory || !volDir.canRead()) {
                    continue
                }
                val canonical = try {
                    volDir.canonicalPath
                } catch (_: Throwable) {
                    volDir.absolutePath
                }
                if (!seenPaths.add(canonical)) continue

                try {
                    val stat = StatFs(canonical)
                    val total = stat.totalBytes.coerceAtLeast(0L)
                    val avail = stat.availableBytes.coerceAtLeast(0L)
                    val used = (total - avail).coerceAtLeast(0L)
                    if (total <= 0L) continue

                    val desc = vol.getDescription(context)?.trim().orEmpty()
                    val isRemovable = vol.isRemovable
                    val isUsb = isRemovable &&
                        (desc.contains("usb", ignoreCase = true) ||
                            canonical.lowercase().contains("usb"))
                    val kind = when {
                        vol.isPrimary || !isRemovable -> "internal"
                        isUsb -> "usb"
                        else -> "sd"
                    }
                    val label = when {
                        kind == "internal" -> "Internal Storage"
                        desc.isNotEmpty() -> desc
                        kind == "usb" -> "USB Storage"
                        else -> "SD Card"
                    }
                    volumes.add(
                        mapOf(
                            "id" to canonical,
                            "label" to label,
                            "kind" to kind,
                            "path" to canonical,
                            "isRemovable" to isRemovable,
                            "totalBytes" to total,
                            "availableBytes" to avail,
                            "usedBytes" to used,
                        ),
                    )
                } catch (_: Throwable) {
                    // Skip unreadable StatFs mountpoints safely.
                }
            }
        }

        if (volumes.isEmpty()) {
            val fallback = Environment.getExternalStorageDirectory() ?: File("/storage/emulated/0")
            if (fallback.exists() && fallback.canRead()) {
                val stats = getStorageStats()
                volumes.add(
                    mapOf(
                        "id" to fallback.absolutePath,
                        "label" to "Internal Storage",
                        "kind" to "internal",
                        "path" to fallback.absolutePath,
                        "isRemovable" to false,
                        "totalBytes" to (stats["totalBytes"] ?: 0L),
                        "availableBytes" to (stats["availableBytes"] ?: 0L),
                        "usedBytes" to (stats["usedBytes"] ?: 0L),
                    ),
                )
            }
        }
        return volumes
    }

    private fun resolveLegacyVolumeDir(uuid: String?): File? {
        if (uuid.isNullOrBlank()) return null
        val candidate = File("/storage/$uuid")
        if (candidate.exists() && candidate.isDirectory && candidate.canRead()) {
            return candidate
        }
        val appExtDirs = context.getExternalFilesDirs(null)
        for (ext in appExtDirs) {
            if (ext == null) continue
            val path = ext.absolutePath
            val marker = "/Android/"
            val idx = path.indexOf(marker)
            if (idx > 0) {
                val root = File(path.substring(0, idx))
                if (root.absolutePath.contains(uuid, ignoreCase = true) && root.canRead()) {
                    return root
                }
            }
        }
        return null
    }

    fun shareFiles(paths: List<String>): OpenFileOutcome {
        val existing = paths.map { File(it) }.filter { it.exists() && it.isFile }
        if (existing.isEmpty()) {
            return OpenFileOutcome.Error("FILE_NOT_FOUND", "No shareable files found.")
        }
        val authority = "${context.packageName}.fileprovider"
        val uris = ArrayList<Uri>(existing.size)
        for (f in existing) {
            try {
                uris.add(FileProvider.getUriForFile(context, authority, f))
            } catch (_: Throwable) {}
        }
        if (uris.isEmpty()) {
            return OpenFileOutcome.Error("URI_UNSUPPORTED", "Cannot share selected file path.")
        }

        val intent = if (uris.size == 1) {
            val mime = inferMimeType(existing.first().name) ?: "*/*"
            Intent(Intent.ACTION_SEND).apply {
                type = mime
                putExtra(Intent.EXTRA_STREAM, uris.first())
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            }
        } else {
            Intent(Intent.ACTION_SEND_MULTIPLE).apply {
                type = "*/*"
                putParcelableArrayListExtra(Intent.EXTRA_STREAM, uris)
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            }
        }
        val chooser = Intent.createChooser(intent, "Share files").apply {
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        }
        return try {
            context.startActivity(chooser)
            OpenFileOutcome.Opened
        } catch (_: ActivityNotFoundException) {
            OpenFileOutcome.Error("NO_APP_FOUND", "No app available to share files.")
        } catch (e: Exception) {
            OpenFileOutcome.Error("SHARE_FAILED", e.message ?: "Could not share files.")
        }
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
            thumbFile.setLastModified(System.currentTimeMillis())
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
        try {
            retriever.setDataSource(file.absolutePath)
            val durStr = retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_DURATION)
            durationMs = durStr?.toLongOrNull()?.coerceAtLeast(0L) ?: 0L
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
            val generated: Bitmap? = ThumbnailUtils.createVideoThumbnail(
                file,
                Size(boundedMax, boundedMax),
                null,
            )
            val finalBitmap = generated ?: return null
            bitmap = finalBitmap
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
            if (bitmap != null && !bitmap.isRecycled) {
                bitmap.recycle()
            }
        }
    }

    fun pruneVideoThumbnailCache(maxBytes: Long = DEFAULT_THUMB_CACHE_CAP_BYTES) {
        val cacheDir = File(context.cacheDir, "ordo_vthumbs")
        if (!cacheDir.exists() || !cacheDir.isDirectory) return
        val entries = cacheDir.listFiles()?.filter { it.isFile } ?: return
        var totalSize = entries.sumOf { it.length() }
        if (totalSize <= maxBytes) return

        val orderedOldestFirst = entries.sortedBy { it.lastModified() }
        for (entry in orderedOldestFirst) {
            if (totalSize <= maxBytes) break
            val size = entry.length()
            if (entry.delete()) {
                totalSize -= size
                if (entry.name.endsWith(".jpg")) {
                    val durSidecar = File(cacheDir, entry.nameWithoutExtension + ".dur")
                    if (durSidecar.exists()) {
                        val durSize = durSidecar.length()
                        if (durSidecar.delete()) totalSize -= durSize
                    }
                }
            }
        }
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
