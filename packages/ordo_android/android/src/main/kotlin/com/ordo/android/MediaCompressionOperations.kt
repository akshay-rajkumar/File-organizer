package com.ordo.android

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Matrix
import android.media.MediaMetadataRetriever
import android.media.MediaScannerConnection
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import androidx.exifinterface.media.ExifInterface
import androidx.media3.common.Effect
import androidx.media3.common.MediaItem
import androidx.media3.common.MimeTypes
import androidx.media3.common.util.UnstableApi
import androidx.media3.effect.Presentation
import androidx.media3.transformer.Composition
import androidx.media3.transformer.DefaultEncoderFactory
import androidx.media3.transformer.Effects
import androidx.media3.transformer.EditedMediaItem
import androidx.media3.transformer.ExportException
import androidx.media3.transformer.ExportResult
import androidx.media3.transformer.ProgressHolder
import androidx.media3.transformer.Transformer
import androidx.media3.transformer.VideoEncoderSettings
import java.io.File
import java.io.FileOutputStream
import java.util.UUID
import kotlin.math.max
import kotlin.math.roundToInt

@UnstableApi
internal class MediaCompressionOperations(
    private val context: Context,
) {
    private val mainHandler = Handler(Looper.getMainLooper())
    private var activeTransformer: Transformer? = null
    private var activeTempFile: File? = null
    private var progressRunnable: Runnable? = null
    private var activeVideoCallback: ((Map<String, Any?>) -> Unit)? = null

    fun compressImage(
        sourcePath: String,
        maxDimension: Int,
        quality: Int,
        outputFormat: String,
        saveMode: String,
    ): Map<String, Any?> {
        val sourceFile = File(sourcePath)
        if (!sourceFile.exists() || !sourceFile.isFile) {
            return errorMap(sourcePath, 0L, "Source image no longer exists.")
        }
        val origBytes = sourceFile.length()
        if (origBytes <= 0L) {
            return errorMap(sourcePath, 0L, "Source image is empty.")
        }

        val sourceExt = sourceFile.extension.lowercase()
        val (targetExt, compressFormat) = resolveImageFormat(outputFormat, sourceExt)

        val exifIn = try {
            ExifInterface(sourceFile.absolutePath)
        } catch (_: Exception) {
            null
        }
        val orientation = exifIn?.getAttributeInt(
            ExifInterface.TAG_ORIENTATION,
            ExifInterface.ORIENTATION_NORMAL,
        ) ?: ExifInterface.ORIENTATION_NORMAL

        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeFile(sourceFile.absolutePath, bounds)
        val origW = bounds.outWidth
        val origH = bounds.outHeight
        if (origW <= 0 || origH <= 0) {
            return errorMap(sourcePath, origBytes, "Could not decode image dimensions.")
        }

        val clampedMax = maxDimension.coerceIn(320, 4096)
        val clampedQuality = quality.coerceIn(30, 98)
        var inSampleSize = 1
        val longEdge = max(origW, origH)
        while ((longEdge / (inSampleSize * 2)) >= clampedMax) {
            inSampleSize *= 2
        }

        val decodeOpts = BitmapFactory.Options().apply {
            inSampleSize = inSampleSize
            inPreferredConfig = Bitmap.Config.ARGB_8888
        }

        val parentDir = sourceFile.parentFile ?: return errorMap(sourcePath, origBytes, "Invalid parent folder.")
        val tempFile = File(parentDir, ".ordo_tmp_${UUID.randomUUID()}.$targetExt")

        var decoded: Bitmap? = null
        var rotated: Bitmap? = null
        var scaled: Bitmap? = null
        try {
            decoded = BitmapFactory.decodeFile(sourceFile.absolutePath, decodeOpts)
                ?: return errorMap(sourcePath, origBytes, "Failed to decode image.")

            val rotMatrix = buildOrientationMatrix(orientation)
            rotated = if (!rotMatrix.isIdentity) {
                Bitmap.createBitmap(decoded, 0, 0, decoded.width, decoded.height, rotMatrix, true)
            } else {
                decoded
            }

            val curW = rotated.width
            val curH = rotated.height
            val curMax = max(curW, curH)
            scaled = if (curMax > clampedMax) {
                val scale = clampedMax.toDouble() / curMax.toDouble()
                val dstW = (curW * scale).roundToInt().coerceAtLeast(1)
                val dstH = (curH * scale).roundToInt().coerceAtLeast(1)
                Bitmap.createScaledBitmap(rotated, dstW, dstH, true)
            } else {
                rotated
            }

            FileOutputStream(tempFile).use { fos ->
                val ok = scaled.compress(compressFormat, clampedQuality, fos)
                fos.flush()
                if (!ok) {
                    tempFile.delete()
                    return errorMap(sourcePath, origBytes, "Bitmap encoder rejected format.")
                }
            }

            val outBytes = tempFile.length()
            if (outBytes <= 0L || outBytes >= origBytes) {
                tempFile.delete()
                return skippedOptimalMap(sourcePath, origBytes)
            }

            if (targetExt == "jpg" && exifIn != null) {
                copySafeExifTags(exifIn, tempFile.absolutePath)
            }

            val finalFile = finalizeOutputFile(
                sourceFile = sourceFile,
                tempFile = tempFile,
                targetExt = targetExt,
                saveMode = saveMode,
            ) ?: return errorMap(sourcePath, origBytes, "Failed finalizing compressed image.")

            val scanList = mutableListOf(finalFile.absolutePath)
            if (saveMode == "replaceOriginal" && finalFile.absolutePath != sourceFile.absolutePath) {
                scanList.add(sourceFile.absolutePath)
            }
            MediaScannerConnection.scanFile(context, scanList.toTypedArray(), null, null)

            val saved = origBytes - outBytes
            val pct = (saved.toDouble() / origBytes.toDouble()) * 100.0
            return mapOf(
                "sourcePath" to sourcePath,
                "outputPath" to finalFile.absolutePath,
                "originalBytes" to origBytes,
                "compressedBytes" to outBytes,
                "savedBytes" to saved,
                "savingsPercent" to pct,
                "skippedAlreadyOptimal" to false,
                "error" to null,
            )
        } catch (t: Throwable) {
            tempFile.delete()
            return errorMap(sourcePath, origBytes, t.message ?: "Image compression failed.")
        } finally {
            if (scaled != null && scaled !== rotated && scaled !== decoded && !scaled.isRecycled) {
                scaled.recycle()
            }
            if (rotated != null && rotated !== decoded && !rotated.isRecycled) {
                rotated.recycle()
            }
            if (decoded != null && !decoded.isRecycled) {
                decoded.recycle()
            }
        }
    }

    fun startVideoCompression(
        sourcePath: String,
        maxHeight: Int,
        targetBitrateBps: Int,
        saveMode: String,
        onProgress: (Int) -> Unit,
        onFinished: (Map<String, Any?>) -> Unit,
    ) {
        if (activeTransformer != null) {
            onFinished(errorMap(sourcePath, 0L, "Another video compression is already running."))
            return
        }

        val sourceFile = File(sourcePath)
        if (!sourceFile.exists() || !sourceFile.isFile) {
            onFinished(errorMap(sourcePath, 0L, "Source video no longer exists."))
            return
        }
        val origBytes = sourceFile.length()
        if (origBytes <= 0L) {
            onFinished(errorMap(sourcePath, 0L, "Source video is empty."))
            return
        }
        val parentDir = sourceFile.parentFile ?: run {
            onFinished(errorMap(sourcePath, origBytes, "Invalid parent directory."))
            return
        }

        var logicalWidth = 0
        var logicalHeight = 0
        val retriever = MediaMetadataRetriever()
        try {
            retriever.setDataSource(sourceFile.absolutePath)
            val w = retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_VIDEO_WIDTH)
                ?.toIntOrNull() ?: 0
            val h = retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_VIDEO_HEIGHT)
                ?.toIntOrNull() ?: 0
            val rot = retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_VIDEO_ROTATION)
                ?.toIntOrNull() ?: 0
            if (rot == 90 || rot == 270) {
                logicalWidth = h
                logicalHeight = w
            } else {
                logicalWidth = w
                logicalHeight = h
            }
        } catch (_: Throwable) {
            logicalWidth = 0
            logicalHeight = 0
        } finally {
            try {
                retriever.release()
            } catch (_: Throwable) {
            }
        }

        val tempFile = File(parentDir, ".ordo_vtmp_${UUID.randomUUID()}.mp4")
        val videoEffects = mutableListOf<Effect>()
        val targetH = maxHeight.coerceIn(360, 2160)
        if (logicalHeight > targetH) {
            // Align both width and height to 16-pixel macroblock boundaries for older OEM encoders (API 29-31).
            val alignedH = (targetH and 15.inv()).coerceAtLeast(352)
            if (logicalWidth > 0) {
                val scaledW = (logicalWidth * (alignedH / logicalHeight.toDouble())).roundToInt()
                val alignedW = (scaledW and 15.inv()).coerceAtLeast(16)
                videoEffects.add(
                    Presentation.createForWidthAndHeight(
                        alignedW,
                        alignedH,
                        Presentation.LAYOUT_SCALE_TO_FIT,
                    ),
                )
            } else {
                videoEffects.add(Presentation.createForHeight(alignedH))
            }
        }

        val encoderFactory = DefaultEncoderFactory.Builder(context)
            .setRequestedVideoEncoderSettings(
                VideoEncoderSettings.Builder()
                    .setBitrate(targetBitrateBps.coerceIn(300_000, 20_000_000))
                    .build(),
            )
            .build()

        activeTempFile = tempFile
        activeVideoCallback = onFinished

        val listener = object : Transformer.Listener {
            override fun onCompleted(composition: Composition, exportResult: ExportResult) {
                cleanupProgressPolling()
                activeTransformer = null
                activeTempFile = null
                val cb = activeVideoCallback
                activeVideoCallback = null
                onProgress(100)

                val outBytes = tempFile.length()
                if (!tempFile.exists() || outBytes <= 0L || outBytes >= origBytes) {
                    tempFile.delete()
                    cb?.invoke(skippedOptimalMap(sourcePath, origBytes))
                    return
                }

                val finalFile = finalizeOutputFile(
                    sourceFile = sourceFile,
                    tempFile = tempFile,
                    targetExt = "mp4",
                    saveMode = saveMode,
                )
                if (finalFile == null) {
                    tempFile.delete()
                    cb?.invoke(errorMap(sourcePath, origBytes, "Failed saving compressed video."))
                    return
                }

                val scanList = mutableListOf(finalFile.absolutePath)
                if (saveMode == "replaceOriginal" && finalFile.absolutePath != sourceFile.absolutePath) {
                    scanList.add(sourceFile.absolutePath)
                }
                MediaScannerConnection.scanFile(context, scanList.toTypedArray(), null, null)

                val saved = origBytes - outBytes
                val pct = (saved.toDouble() / origBytes.toDouble()) * 100.0
                cb?.invoke(
                    mapOf(
                        "sourcePath" to sourcePath,
                        "outputPath" to finalFile.absolutePath,
                        "originalBytes" to origBytes,
                        "compressedBytes" to outBytes,
                        "savedBytes" to saved,
                        "savingsPercent" to pct,
                        "skippedAlreadyOptimal" to false,
                        "error" to null,
                    ),
                )
            }

            override fun onError(
                composition: Composition,
                exportResult: ExportResult,
                exportException: ExportException,
            ) {
                cleanupProgressPolling()
                activeTransformer = null
                activeTempFile = null
                tempFile.delete()
                val cb = activeVideoCallback
                activeVideoCallback = null
                val friendlyReason = when {
                    exportException.errorCode == ExportException.ERROR_CODE_ENCODER_INIT_FAILED ||
                        exportException.errorCode == ExportException.ERROR_CODE_ENCODING_FORMAT_UNSUPPORTED ->
                        "This device's hardware encoder cannot compress this video format."
                    exportException.errorCode == ExportException.ERROR_CODE_MUXING_FAILED ->
                        "Video muxer failed while writing output."
                    else -> exportException.message ?: "Hardware video encoder failed (${exportException.errorCodeName})."
                }
                cb?.invoke(
                    errorMap(
                        sourcePath,
                        origBytes,
                        friendlyReason,
                    ),
                )
            }
        }

        val transformer = Transformer.Builder(context)
            .setVideoMimeType(MimeTypes.VIDEO_H264)
            .setEncoderFactory(encoderFactory)
            .addListener(listener)
            .build()

        val editedMediaItem = EditedMediaItem.Builder(MediaItem.fromUri(Uri.fromFile(sourceFile)))
            .setEffects(Effects(emptyList(), videoEffects))
            .build()

        activeTransformer = transformer
        val holder = ProgressHolder()
        val poll = object : Runnable {
            override fun run() {
                val t = activeTransformer ?: return
                val state = t.getProgress(holder)
                if (state == Transformer.PROGRESS_STATE_AVAILABLE) {
                    onProgress(holder.progress.coerceIn(0, 99))
                }
                mainHandler.postDelayed(this, 150L)
            }
        }
        progressRunnable = poll

        try {
            transformer.start(editedMediaItem, tempFile.absolutePath)
            mainHandler.postDelayed(poll, 150L)
        } catch (t: Throwable) {
            cleanupProgressPolling()
            activeTransformer = null
            activeTempFile = null
            activeVideoCallback = null
            tempFile.delete()
            onFinished(errorMap(sourcePath, origBytes, t.message ?: "Could not start video compression."))
        }
    }

    fun cancelVideoCompression(): Boolean {
        cleanupProgressPolling()
        val t = activeTransformer
        val tmp = activeTempFile
        val cb = activeVideoCallback
        activeTransformer = null
        activeTempFile = null
        activeVideoCallback = null
        if (t != null) {
            try {
                t.cancel()
            } catch (_: Throwable) {
            }
        }
        tmp?.delete()
        cb?.invoke(errorMap("", 0L, "Compression cancelled."))
        return t != null
    }

    private fun cleanupProgressPolling() {
        progressRunnable?.let { mainHandler.removeCallbacks(it) }
        progressRunnable = null
    }

    private fun resolveImageFormat(
        outputFormat: String,
        sourceExt: String,
    ): Pair<String, Bitmap.CompressFormat> {
        val webpFormat = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            Bitmap.CompressFormat.WEBP_LOSSY
        } else {
            @Suppress("DEPRECATION")
            Bitmap.CompressFormat.WEBP
        }
        return when (outputFormat) {
            "webp" -> "webp" to webpFormat
            "jpeg" -> "jpg" to Bitmap.CompressFormat.JPEG
            else -> when (sourceExt) {
                "webp" -> "webp" to webpFormat
                "png" -> "png" to Bitmap.CompressFormat.PNG
                else -> "jpg" to Bitmap.CompressFormat.JPEG
            }
        }
    }

    private fun buildOrientationMatrix(orientation: Int): Matrix {
        val m = Matrix()
        when (orientation) {
            ExifInterface.ORIENTATION_FLIP_HORIZONTAL -> m.setScale(-1f, 1f)
            ExifInterface.ORIENTATION_ROTATE_180 -> m.setRotate(180f)
            ExifInterface.ORIENTATION_FLIP_VERTICAL -> {
                m.setRotate(180f)
                m.postScale(-1f, 1f)
            }
            ExifInterface.ORIENTATION_TRANSPOSE -> {
                m.setRotate(90f)
                m.postScale(-1f, 1f)
            }
            ExifInterface.ORIENTATION_ROTATE_90 -> m.setRotate(90f)
            ExifInterface.ORIENTATION_TRANSVERSE -> {
                m.setRotate(270f)
                m.postScale(-1f, 1f)
            }
            ExifInterface.ORIENTATION_ROTATE_270 -> m.setRotate(270f)
        }
        return m
    }

    private fun copySafeExifTags(sourceExif: ExifInterface, destPath: String) {
        try {
            val destExif = ExifInterface(destPath)
            val tags = arrayOf(
                ExifInterface.TAG_DATETIME,
                ExifInterface.TAG_DATETIME_ORIGINAL,
                ExifInterface.TAG_MAKE,
                ExifInterface.TAG_MODEL,
                ExifInterface.TAG_GPS_LATITUDE,
                ExifInterface.TAG_GPS_LATITUDE_REF,
                ExifInterface.TAG_GPS_LONGITUDE,
                ExifInterface.TAG_GPS_LONGITUDE_REF,
            )
            for (tag in tags) {
                val valStr = sourceExif.getAttribute(tag)
                if (valStr != null) {
                    destExif.setAttribute(tag, valStr)
                }
            }
            // Pixels are already rotated upright; prevent double rotation.
            destExif.setAttribute(
                ExifInterface.TAG_ORIENTATION,
                ExifInterface.ORIENTATION_NORMAL.toString(),
            )
            destExif.saveAttributes()
        } catch (_: Exception) {
            // Non-fatal.
        }
    }

    private fun finalizeOutputFile(
        sourceFile: File,
        tempFile: File,
        targetExt: String,
        saveMode: String,
    ): File? {
        val parent = sourceFile.parentFile ?: return null
        val baseName = sourceFile.nameWithoutExtension
        if (saveMode == "replaceOriginal") {
            val destFile = File(parent, "$baseName.$targetExt")
            if (destFile.absolutePath == sourceFile.absolutePath) {
                val backup = File(parent, ".ordo_bak_${UUID.randomUUID()}")
                if (!sourceFile.renameTo(backup)) {
                    tempFile.delete()
                    return null
                }
                if (tempFile.renameTo(sourceFile) && sourceFile.length() > 0L) {
                    backup.delete()
                    return sourceFile
                }
                // Rollback cleanly on unexpected filesystem failure.
                if (!sourceFile.exists()) {
                    backup.renameTo(sourceFile)
                }
                tempFile.delete()
                return null
            }
            val uniqueDest = nextAvailableFile(parent, baseName, targetExt)
            if (tempFile.renameTo(uniqueDest) && uniqueDest.length() > 0L) {
                sourceFile.delete()
                return uniqueDest
            }
            tempFile.delete()
            return null
        }

        val copyFile = nextAvailableFile(parent, "${baseName}_compressed", targetExt)
        if (tempFile.renameTo(copyFile) && copyFile.length() > 0L) {
            return copyFile
        }
        tempFile.delete()
        return null
    }

    private fun nextAvailableFile(dir: File, baseName: String, ext: String): File {
        var candidate = File(dir, "$baseName.$ext")
        if (!candidate.exists()) return candidate
        var n = 1
        while (n < 1000) {
            candidate = File(dir, "$baseName ($n).$ext")
            if (!candidate.exists()) return candidate
            n++
        }
        return File(dir, "${baseName}_${System.currentTimeMillis()}.$ext")
    }

    private fun skippedOptimalMap(sourcePath: String, origBytes: Long): Map<String, Any?> = mapOf(
        "sourcePath" to sourcePath,
        "outputPath" to null,
        "originalBytes" to origBytes,
        "compressedBytes" to origBytes,
        "savedBytes" to 0L,
        "savingsPercent" to 0.0,
        "skippedAlreadyOptimal" to true,
        "error" to null,
    )

    private fun errorMap(sourcePath: String, origBytes: Long, message: String): Map<String, Any?> = mapOf(
        "sourcePath" to sourcePath,
        "outputPath" to null,
        "originalBytes" to origBytes,
        "compressedBytes" to origBytes,
        "savedBytes" to 0L,
        "savingsPercent" to 0.0,
        "skippedAlreadyOptimal" to false,
        "error" to message,
    )
}
