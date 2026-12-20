package com.tidyflow.android

import android.Manifest
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.media.MediaScannerConnection
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.os.StatFs
import android.provider.Settings
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.withTimeoutOrNull
import java.io.File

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
        var remaining = cleanPaths.size
        MediaScannerConnection.scanFile(
            context,
            cleanPaths.toTypedArray(),
            null,
        ) { _, _ ->
            remaining -= 1
            if (remaining <= 0 && !done.isCompleted) {
                done.complete(cleanPaths.size)
            }
        }
        return withTimeoutOrNull(3000L) { done.await() } ?: cleanPaths.size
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
}
