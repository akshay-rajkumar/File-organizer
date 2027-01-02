package com.ordo.android

import android.app.Activity
import android.app.RecoverableSecurityException
import android.content.ContentUris
import android.content.ContentValues
import android.content.Context
import android.content.IntentSender
import android.database.Cursor
import android.media.MediaScannerConnection
import android.net.Uri
import android.os.Build
import android.provider.DocumentsContract
import android.provider.MediaStore
import android.system.Os
import io.flutter.plugin.common.MethodChannel
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.withTimeoutOrNull
import java.io.File

internal data class PendingConsentRename(
    val sourcePath: String,
    val mediaUri: Uri,
    val newFileName: String,
    val oldFileName: String,
    val expectedSize: Long?,
    val result: MethodChannel.Result,
)

/**
 * Safe, non-overwriting, same-directory rename operations for Android 10–17:
 * 1. Direct filesystem same-parent rename (`Os.rename` / `File.renameTo`) when permitted
 * 2. SAF `DocumentsContract.renameDocument` for `content://` tree/document URIs
 * 3. `MediaStore` `DISPLAY_NAME` update + Android 11+ `createWriteRequest` user consent fallback
 *
 * Strictly NEVER changes extension, moves folders, or falls back to copy-and-delete.
 */
internal class SafeRenameOperations(private val context: Context) {

    sealed class Outcome {
        data class Done(val payload: Map<String, Any?>) : Outcome()
        data class NeedsConsent(
            val intentSender: IntentSender,
            val mediaUri: Uri,
            val oldFileName: String,
            val newFileName: String,
            val expectedSize: Long?,
        ) : Outcome()
    }

    fun canRenameDirectly(sourcePath: String, sourceUri: String?): Boolean {
        if (!sourceUri.isNullOrBlank() && sourceUri.startsWith("content://")) {
            val uri = Uri.parse(sourceUri)
            if (DocumentsContract.isDocumentUri(context, uri)) {
                return queryDocumentSupportsRename(uri)
            }
            return false
        }
        val file = File(sourcePath)
        val parent = file.parentFile ?: return false
        return file.exists() && file.isFile && parent.canWrite()
    }

    suspend fun safeRenameFile(
        sourcePath: String,
        sourceUri: String?,
        newFileName: String,
        expectedSize: Long?,
    ): Outcome {
        val trimmedNew = newFileName.trim()
        val sourceFile = File(sourcePath)
        val oldFileName = sourceFile.name.ifEmpty {
            queryDisplayNameFromUri(sourceUri) ?: ""
        }

        if (trimmedNew.isEmpty() ||
            trimmedNew.contains('/') ||
            trimmedNew.contains('\\') ||
            trimmedNew.contains("..")
        ) {
            return Outcome.Done(
                errorMap(
                    sourcePath = sourcePath,
                    oldFileName = oldFileName,
                    newFileName = trimmedNew,
                    code = "INVALID_NAME",
                    message = "Target filename contains invalid path characters.",
                ),
            )
        }

        val oldExt = oldFileName.substringAfterLast('.', "").lowercase()
        val newExt = trimmedNew.substringAfterLast('.', "").lowercase()
        if (oldExt != newExt) {
            return Outcome.Done(
                errorMap(
                    sourcePath = sourcePath,
                    oldFileName = oldFileName,
                    newFileName = trimmedNew,
                    code = "EXTENSION_MISMATCH",
                    message = "Rename cannot alter the original file extension.",
                ),
            )
        }

        // Case 1: Content URI via SAF / MediaStore
        if (!sourceUri.isNullOrBlank() && sourceUri.startsWith("content://")) {
            val uri = Uri.parse(sourceUri)
            if (DocumentsContract.isDocumentUri(context, uri)) {
                return Outcome.Done(
                    renameViaSaf(uri, sourcePath, oldFileName, trimmedNew),
                )
            }
            return renameViaMediaStore(
                uri = uri,
                sourcePath = sourcePath,
                oldFileName = oldFileName,
                newFileName = trimmedNew,
                expectedSize = expectedSize,
            )
        }

        // Case 2: Standard POSIX file path in shared/app storage
        if (!sourceFile.exists() || !sourceFile.isFile) {
            return Outcome.Done(
                errorMap(
                    sourcePath = sourcePath,
                    oldFileName = oldFileName,
                    newFileName = trimmedNew,
                    code = "NOT_FOUND",
                    message = "Source file no longer exists.",
                ),
            )
        }

        val actualSize = sourceFile.length()
        if (expectedSize != null && expectedSize > 0 && actualSize != expectedSize) {
            return Outcome.Done(
                errorMap(
                    sourcePath = sourcePath,
                    oldFileName = oldFileName,
                    newFileName = trimmedNew,
                    code = "SIZE_CHANGED",
                    message = "File was modified before rename could execute.",
                ),
            )
        }

        val parentDir = sourceFile.parentFile
        if (parentDir == null) {
            return Outcome.Done(
                errorMap(
                    sourcePath = sourcePath,
                    oldFileName = oldFileName,
                    newFileName = trimmedNew,
                    code = "INVALID_PARENT",
                    message = "Source file has no valid parent folder.",
                ),
            )
        }

        val targetFile = File(parentDir, trimmedNew)
        if (sourceFile.absolutePath == targetFile.absolutePath) {
            return Outcome.Done(
                successMap(
                    sourcePath = sourcePath,
                    newPath = targetFile.absolutePath,
                    oldFileName = oldFileName,
                    newFileName = targetFile.name,
                    mechanism = "noop",
                    fileSizeBytes = actualSize,
                ),
            )
        }

        // Revalidate case-insensitive conflict on disk before renaming.
        val siblings = parentDir.listFiles() ?: emptyArray()
        for (sibling in siblings) {
            if (sibling.name.equals(trimmedNew, ignoreCase = true) &&
                !sibling.name.equals(oldFileName, ignoreCase = true)
            ) {
                return Outcome.Done(
                    errorMap(
                        sourcePath = sourcePath,
                        oldFileName = oldFileName,
                        newFileName = trimmedNew,
                        code = "TARGET_EXISTS",
                        message = "A file named \"${sibling.name}\" already exists.",
                    ),
                )
            }
        }

        // Perform strict same-directory rename (NO copy-and-delete fallback!).
        val directSuccess = try {
            Os.rename(sourceFile.absolutePath, targetFile.absolutePath)
            true
        } catch (_: Throwable) {
            sourceFile.renameTo(targetFile)
        }

        if (directSuccess && targetFile.exists()) {
            refreshMediaStorePaths(listOf(sourceFile.absolutePath, targetFile.absolutePath))
            return Outcome.Done(
                successMap(
                    sourcePath = sourcePath,
                    newPath = targetFile.absolutePath,
                    oldFileName = oldFileName,
                    newFileName = targetFile.name,
                    mechanism = "direct_fs",
                    fileSizeBytes = targetFile.length(),
                ),
            )
        }

        // Fallback cleanly to MediaStore DISPLAY_NAME + consent prompt if indexed in MediaStore.
        val mediaUri = findMediaStoreUriForPath(sourcePath)
        if (mediaUri != null) {
            return renameViaMediaStore(
                uri = mediaUri,
                sourcePath = sourcePath,
                oldFileName = oldFileName,
                newFileName = trimmedNew,
                expectedSize = actualSize,
            )
        }

        return Outcome.Done(
            errorMap(
                sourcePath = sourcePath,
                oldFileName = oldFileName,
                newFileName = trimmedNew,
                code = "PERMISSION_DENIED",
                message = "Storage location did not permit in-place rename.",
            ),
        )
    }

    fun finishConsentedMediaStoreRename(pending: PendingConsentRename): Map<String, Any?> {
        return when (
            val outcome = updateMediaStoreDisplayName(
                uri = pending.mediaUri,
                sourcePath = pending.sourcePath,
                oldFileName = pending.oldFileName,
                newFileName = pending.newFileName,
                expectedSize = pending.expectedSize,
            )
        ) {
            is Outcome.Done -> outcome.payload
            is Outcome.NeedsConsent -> errorMap(
                sourcePath = pending.sourcePath,
                oldFileName = pending.oldFileName,
                newFileName = pending.newFileName,
                code = "CONSENT_DENIED",
                message = "Permission to modify this media item was denied.",
            )
        }
    }

    private fun renameViaSaf(
        uri: Uri,
        sourcePath: String,
        oldFileName: String,
        newFileName: String,
    ): Map<String, Any?> {
        if (!queryDocumentSupportsRename(uri)) {
            return errorMap(
                sourcePath = sourcePath,
                oldFileName = oldFileName,
                newFileName = newFileName,
                code = "READ_ONLY_PROVIDER",
                message = "This storage provider does not allow renaming files.",
                sourceUri = uri.toString(),
            )
        }

        return try {
            val renamedUri = DocumentsContract.renameDocument(
                context.contentResolver,
                uri,
                newFileName,
            ) ?: return errorMap(
                sourcePath = sourcePath,
                oldFileName = oldFileName,
                newFileName = newFileName,
                code = "SAF_RENAME_FAILED",
                message = "Storage provider rejected the rename request.",
                sourceUri = uri.toString(),
            )

            val verifiedName = queryDisplayNameFromUri(renamedUri.toString()) ?: newFileName
            val parentPath = File(sourcePath).parent
            val updatedPath = if (parentPath != null) File(parentPath, verifiedName).absolutePath else sourcePath
            successMap(
                sourcePath = sourcePath,
                newPath = updatedPath,
                oldFileName = oldFileName,
                newFileName = verifiedName,
                mechanism = "saf_documents_contract",
                sourceUri = uri.toString(),
                newUri = renamedUri.toString(),
            )
        } catch (t: Throwable) {
            errorMap(
                sourcePath = sourcePath,
                oldFileName = oldFileName,
                newFileName = newFileName,
                code = "SAF_ERROR",
                message = t.message ?: "Could not rename SAF document.",
                sourceUri = uri.toString(),
            )
        }
    }

    private fun renameViaMediaStore(
        uri: Uri,
        sourcePath: String,
        oldFileName: String,
        newFileName: String,
        expectedSize: Long?,
    ): Outcome {
        return try {
            updateMediaStoreDisplayName(uri, sourcePath, oldFileName, newFileName, expectedSize)
        } catch (rse: RecoverableSecurityException) {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                val pendingIntent = MediaStore.createWriteRequest(
                    context.contentResolver,
                    listOf(uri),
                )
                Outcome.NeedsConsent(
                    intentSender = pendingIntent.intentSender,
                    mediaUri = uri,
                    oldFileName = oldFileName,
                    newFileName = newFileName,
                    expectedSize = expectedSize,
                )
            } else {
                Outcome.NeedsConsent(
                    intentSender = rse.userAction.actionIntent.intentSender,
                    mediaUri = uri,
                    oldFileName = oldFileName,
                    newFileName = newFileName,
                    expectedSize = expectedSize,
                )
            }
        } catch (se: SecurityException) {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                val pendingIntent = MediaStore.createWriteRequest(
                    context.contentResolver,
                    listOf(uri),
                )
                Outcome.NeedsConsent(
                    intentSender = pendingIntent.intentSender,
                    mediaUri = uri,
                    oldFileName = oldFileName,
                    newFileName = newFileName,
                    expectedSize = expectedSize,
                )
            } else {
                Outcome.Done(
                    errorMap(
                        sourcePath = sourcePath,
                        oldFileName = oldFileName,
                        newFileName = newFileName,
                        code = "SECURITY_ERROR",
                        message = se.message ?: "Permission denied by MediaStore.",
                        sourceUri = uri.toString(),
                    ),
                )
            }
        }
    }

    private fun updateMediaStoreDisplayName(
        uri: Uri,
        sourcePath: String,
        oldFileName: String,
        newFileName: String,
        expectedSize: Long?,
    ): Outcome {
        val values = ContentValues().apply {
            put(MediaStore.MediaColumns.DISPLAY_NAME, newFileName)
        }
        val updatedRows = context.contentResolver.update(uri, values, null, null)
        if (updatedRows <= 0) {
            return Outcome.Done(
                errorMap(
                    sourcePath = sourcePath,
                    oldFileName = oldFileName,
                    newFileName = newFileName,
                    code = "MEDIASTORE_UPDATE_FAILED",
                    message = "MediaStore did not update the filename.",
                    sourceUri = uri.toString(),
                ),
            )
        }

        val parentDir = File(sourcePath).parent
        val verifiedName = queryDisplayNameFromUri(uri.toString()) ?: newFileName
        val newPath = if (parentDir != null) File(parentDir, verifiedName).absolutePath else sourcePath
        return Outcome.Done(
            successMap(
                sourcePath = sourcePath,
                newPath = newPath,
                oldFileName = oldFileName,
                newFileName = verifiedName,
                mechanism = "mediastore",
                sourceUri = uri.toString(),
                newUri = uri.toString(),
                fileSizeBytes = expectedSize,
            ),
        )
    }

    private fun findMediaStoreUriForPath(path: String): Uri? {
        val collection = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            MediaStore.Files.getContentUri(MediaStore.VOLUME_EXTERNAL)
        } else {
            MediaStore.Files.getContentUri("external")
        }
        val projection = arrayOf(MediaStore.Files.FileColumns._ID)
        val selection = "${MediaStore.MediaColumns.DATA} = ?"
        return try {
            context.contentResolver.query(
                collection,
                projection,
                selection,
                arrayOf(path),
                null,
            )?.use { cursor ->
                if (cursor.moveToFirst()) {
                    val id = cursor.getLong(0)
                    ContentUris.withAppendedId(collection, id)
                } else null
            }
        } catch (_: Throwable) {
            null
        }
    }

    private fun queryDocumentSupportsRename(uri: Uri): Boolean {
        return try {
            context.contentResolver.query(
                uri,
                arrayOf(DocumentsContract.Document.COLUMN_FLAGS),
                null,
                null,
                null,
            )?.use { cursor ->
                if (cursor.moveToFirst()) {
                    val flags = cursor.getInt(0)
                    (flags and DocumentsContract.Document.FLAG_SUPPORTS_RENAME) != 0
                } else false
            } ?: false
        } catch (_: Throwable) {
            false
        }
    }

    private fun queryDisplayNameFromUri(uriString: String?): String? {
        if (uriString.isNullOrBlank()) return null
        val uri = Uri.parse(uriString)
        return try {
            context.contentResolver.query(
                uri,
                arrayOf(MediaStore.MediaColumns.DISPLAY_NAME),
                null,
                null,
                null,
            )?.use { cursor: Cursor ->
                if (cursor.moveToFirst()) cursor.getString(0) else null
            }
        } catch (_: Throwable) {
            null
        }
    }

    private suspend fun refreshMediaStorePaths(paths: List<String>) {
        if (paths.isEmpty()) return
        val latch = CompletableDeferred<Unit>()
        var remaining = paths.size
        MediaScannerConnection.scanFile(
            context,
            paths.toTypedArray(),
            null,
        ) { _, _ ->
            remaining--
            if (remaining <= 0 && !latch.isCompleted) {
                latch.complete(Unit)
            }
        }
        withTimeoutOrNull(1200L) { latch.await() }
    }

    private fun successMap(
        sourcePath: String,
        newPath: String,
        oldFileName: String,
        newFileName: String,
        mechanism: String,
        sourceUri: String? = null,
        newUri: String? = null,
        fileSizeBytes: Long? = null,
    ): Map<String, Any?> = mapOf(
        "success" to true,
        "sourcePath" to sourcePath,
        "newPath" to newPath,
        "sourceUri" to sourceUri,
        "newUri" to newUri,
        "oldFileName" to oldFileName,
        "newFileName" to newFileName,
        "mechanism" to mechanism,
        "requiresUserConsent" to false,
        "errorCode" to null,
        "errorMessage" to null,
        "fileSizeBytes" to fileSizeBytes,
    )

    private fun errorMap(
        sourcePath: String,
        oldFileName: String,
        newFileName: String,
        code: String,
        message: String,
        sourceUri: String? = null,
    ): Map<String, Any?> = mapOf(
        "success" to false,
        "sourcePath" to sourcePath,
        "newPath" to null,
        "sourceUri" to sourceUri,
        "newUri" to null,
        "oldFileName" to oldFileName,
        "newFileName" to newFileName,
        "mechanism" to "error",
        "requiresUserConsent" to false,
        "errorCode" to code,
        "errorMessage" to message,
        "fileSizeBytes" to null,
    )
}
