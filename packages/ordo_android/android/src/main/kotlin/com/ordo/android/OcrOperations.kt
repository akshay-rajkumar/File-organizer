package com.ordo.android

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Matrix
import android.graphics.pdf.PdfRenderer
import android.net.Uri
import android.os.ParcelFileDescriptor
import android.util.Log
import androidx.exifinterface.media.ExifInterface
import com.google.mlkit.vision.common.InputImage
import com.google.mlkit.vision.text.Text
import com.google.mlkit.vision.text.TextRecognition
import com.google.mlkit.vision.text.latin.TextRecognizerOptions
import kotlinx.coroutines.suspendCancellableCoroutine
import java.io.ByteArrayOutputStream
import java.io.File
import java.io.FileInputStream
import java.io.InputStream
import java.util.zip.Inflater
import kotlin.coroutines.resume
import kotlin.math.max
import kotlin.math.min

/**
 * Offline, privacy-preserving, memory-bounded content extraction using:
 * - Exif-aware downsampled Bitmap decoding + bundled ML Kit Text Recognition
 * - Bounded PDF embedded text parsing + Android PdfRenderer OCR fallback
 */
internal class OcrOperations(private val context: Context) {

    companion object {
        private const val TAG = "OrdoOcrOps"
        private const val MAX_PDF_BYTES_TO_SCAN = 2 * 1024 * 1024
        private val IMAGE_EXTENSIONS = setOf("jpg", "jpeg", "png", "webp")
        private val STATUS_BAR_NOISE = Regex(
            """^(\d{1,2}:\d{2}(\s*[AP]M)?|5G|4G|LTE|VoLTE|\d{1,3}%)$""",
            RegexOption.IGNORE_CASE,
        )
    }

    private val recognizer by lazy {
        TextRecognition.getClient(TextRecognizerOptions.DEFAULT_OPTIONS)
    }

    suspend fun extractFileContent(
        sourcePath: String,
        sourceUri: String?,
        maxChars: Int,
        maxPages: Int,
        isLowRamDevice: Boolean,
    ): Map<String, Any?> {
        val file = File(sourcePath)
        val fileName = file.name.ifEmpty { "file" }
        val ext = file.extension.lowercase()
        val modifiedMs = if (file.exists()) file.lastModified() else System.currentTimeMillis()
        val fileSize = if (file.exists()) file.length() else 0L

        if (ext == "pdf") {
            return extractPdf(
                file = file,
                sourcePath = sourcePath,
                sourceUri = sourceUri,
                fileName = fileName,
                fileSize = fileSize,
                modifiedMs = modifiedMs,
                maxChars = maxChars,
                maxPages = maxPages.coerceIn(1, 5),
                isLowRamDevice = isLowRamDevice,
            )
        }

        if (IMAGE_EXTENSIONS.contains(ext)) {
            return extractImage(
                file = file,
                sourcePath = sourcePath,
                sourceUri = sourceUri,
                fileName = fileName,
                ext = ".$ext",
                fileSize = fileSize,
                modifiedMs = modifiedMs,
                maxChars = maxChars,
                isLowRamDevice = isLowRamDevice,
            )
        }

        return mapOf(
            "sourcePath" to sourcePath,
            "fileName" to fileName,
            "extension" to if (ext.isEmpty()) "" else ".$ext",
            "fileSizeBytes" to fileSize,
            "modifiedAtMs" to modifiedMs,
            "extractionSource" to "unsupported",
            "rawText" to "",
            "titleLines" to emptyList<String>(),
            "headings" to emptyList<String>(),
            "ocrBlocks" to emptyList<String>(),
            "pageCount" to 0,
            "isTruncated" to false,
            "isEncrypted" to false,
            "isUnsupported" to true,
            "warningMessage" to "Format .$ext is not supported by native OCR extractor.",
        )
    }

    private suspend fun extractImage(
        file: File,
        sourcePath: String,
        sourceUri: String?,
        fileName: String,
        ext: String,
        fileSize: Long,
        modifiedMs: Long,
        maxChars: Int,
        isLowRamDevice: Boolean,
    ): Map<String, Any?> {
        val maxDim = if (isLowRamDevice) 1280 else 1600
        var bitmap: Bitmap? = null
        try {
            bitmap = decodeOrientedBitmap(
                file = file,
                sourceUri = sourceUri,
                maxDim = maxDim,
            )
            if (bitmap == null) {
                return mapOf(
                    "sourcePath" to sourcePath,
                    "fileName" to fileName,
                    "extension" to ext,
                    "fileSizeBytes" to fileSize,
                    "modifiedAtMs" to modifiedMs,
                    "extractionSource" to "filenameOnly",
                    "rawText" to "",
                    "titleLines" to emptyList<String>(),
                    "headings" to emptyList<String>(),
                    "ocrBlocks" to emptyList<String>(),
                    "pageCount" to 0,
                    "isTruncated" to false,
                    "isEncrypted" to false,
                    "isUnsupported" to false,
                    "warningMessage" to "Unable to decode image bitmap safely.",
                )
            }

            val ocr = runTextRecognition(bitmap)
            val parsed = parseOcrStructure(
                visionText = ocr,
                imageHeight = bitmap.height,
                maxChars = maxChars,
            )
            return mapOf(
                "sourcePath" to sourcePath,
                "fileName" to fileName,
                "extension" to ext,
                "fileSizeBytes" to fileSize,
                "modifiedAtMs" to modifiedMs,
                "extractionSource" to "imageOcr",
                "rawText" to parsed.rawText,
                "titleLines" to parsed.titleLines,
                "headings" to parsed.headings,
                "ocrBlocks" to parsed.blocks,
                "pageCount" to 1,
                "isTruncated" to parsed.truncated,
                "isEncrypted" to false,
                "isUnsupported" to false,
                "warningMessage" to null,
            )
        } catch (t: Throwable) {
            Log.w(TAG, "Image OCR fallback for $fileName: ${t.message}")
            return mapOf(
                "sourcePath" to sourcePath,
                "fileName" to fileName,
                "extension" to ext,
                "fileSizeBytes" to fileSize,
                "modifiedAtMs" to modifiedMs,
                "extractionSource" to "filenameOnly",
                "rawText" to "",
                "titleLines" to emptyList<String>(),
                "headings" to emptyList<String>(),
                "ocrBlocks" to emptyList<String>(),
                "pageCount" to 0,
                "isTruncated" to false,
                "isEncrypted" to false,
                "isUnsupported" to false,
                "warningMessage" to "OCR failed; using safe fallback.",
            )
        } finally {
            bitmap?.recycle()
        }
    }

    private suspend fun extractPdf(
        file: File,
        sourcePath: String,
        sourceUri: String?,
        fileName: String,
        fileSize: Long,
        modifiedMs: Long,
        maxChars: Int,
        maxPages: Int,
        isLowRamDevice: Boolean,
    ): Map<String, Any?> {
        // Step 1: Try lightweight bounded embedded PDF text stream extraction first.
        val embedded = tryExtractEmbeddedPdfText(file, sourceUri, maxChars)
        if (embedded.isEncrypted) {
            return mapOf(
                "sourcePath" to sourcePath,
                "fileName" to fileName,
                "extension" to ".pdf",
                "fileSizeBytes" to fileSize,
                "modifiedAtMs" to modifiedMs,
                "extractionSource" to "filenameOnly",
                "rawText" to "",
                "titleLines" to emptyList<String>(),
                "headings" to emptyList<String>(),
                "ocrBlocks" to emptyList<String>(),
                "pageCount" to 0,
                "isTruncated" to false,
                "isEncrypted" to true,
                "isUnsupported" to false,
                "warningMessage" to "PDF is password-protected or encrypted.",
            )
        }

        if (embedded.text.trim().length >= 40) {
            val lines = embedded.text
                .split('\n')
                .map { it.trim() }
                .filter { it.length >= 2 }
            return mapOf(
                "sourcePath" to sourcePath,
                "fileName" to fileName,
                "extension" to ".pdf",
                "fileSizeBytes" to fileSize,
                "modifiedAtMs" to modifiedMs,
                "extractionSource" to "pdfEmbeddedText",
                "rawText" to embedded.text,
                "titleLines" to lines.take(2),
                "headings" to lines.take(6),
                "ocrBlocks" to lines.take(12),
                "pageCount" to embedded.estimatedPages,
                "isTruncated" to embedded.truncated,
                "isEncrypted" to false,
                "isUnsupported" to false,
                "warningMessage" to null,
            )
        }

        // Step 2: Fallback to Android PdfRenderer + bundled ML Kit OCR on pages 1..maxPages.
        var pfd: ParcelFileDescriptor? = null
        var renderer: PdfRenderer? = null
        try {
            pfd = openPdfDescriptor(file, sourceUri)
            if (pfd == null) {
                return pdfFallbackMap(
                    sourcePath, fileName, fileSize, modifiedMs,
                    rawText = embedded.text,
                    warning = "Could not open PDF descriptor.",
                )
            }
            renderer = PdfRenderer(pfd)
            val totalPages = renderer.pageCount
            val pagesToProcess = min(totalPages, maxPages)
            val targetMaxWidth = if (isLowRamDevice) 1100 else 1440

            val combinedText = StringBuilder()
            val titleLines = mutableListOf<String>()
            val headings = mutableListOf<String>()
            val blocks = mutableListOf<String>()

            if (embedded.text.isNotBlank()) {
                combinedText.append(embedded.text).append('\n')
            }

            for (pageIndex in 0 until pagesToProcess) {
                if (combinedText.length >= maxChars) break
                var page: PdfRenderer.Page? = null
                var pageBitmap: Bitmap? = null
                try {
                    page = renderer.openPage(pageIndex)
                    val scale = targetMaxWidth.toFloat() / max(1, page.width)
                    val clampedScale = scale.coerceIn(0.6f, 2.5f)
                    val w = max(1, (page.width * clampedScale).toInt())
                    val h = max(1, (page.height * clampedScale).toInt())
                    pageBitmap = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888)
                    Canvas(pageBitmap).drawColor(Color.WHITE)
                    page.render(pageBitmap, null, null, PdfRenderer.Page.RENDER_MODE_FOR_DISPLAY)

                    val ocr = runTextRecognition(pageBitmap)
                    val parsed = parseOcrStructure(
                        visionText = ocr,
                        imageHeight = h,
                        maxChars = maxChars - combinedText.length,
                    )
                    if (pageIndex == 0) {
                        titleLines.addAll(parsed.titleLines)
                    }
                    headings.addAll(parsed.headings)
                    blocks.addAll(parsed.blocks)
                    if (parsed.rawText.isNotEmpty()) {
                        combinedText.append(parsed.rawText).append('\n')
                    }
                } finally {
                    try {
                        page?.close()
                    } catch (_: Exception) {}
                    pageBitmap?.recycle()
                }
            }

            val finalRaw = combinedText.toString().take(maxChars).trim()
            return mapOf(
                "sourcePath" to sourcePath,
                "fileName" to fileName,
                "extension" to ".pdf",
                "fileSizeBytes" to fileSize,
                "modifiedAtMs" to modifiedMs,
                "extractionSource" to if (finalRaw.isNotEmpty()) "pdfPageOcr" else "filenameOnly",
                "rawText" to finalRaw,
                "titleLines" to titleLines.distinct().take(3),
                "headings" to headings.distinct().take(8),
                "ocrBlocks" to blocks.take(16),
                "pageCount" to totalPages,
                "isTruncated" to (totalPages > pagesToProcess || combinedText.length >= maxChars),
                "isEncrypted" to false,
                "isUnsupported" to false,
                "warningMessage" to null,
            )
        } catch (se: SecurityException) {
            return mapOf(
                "sourcePath" to sourcePath,
                "fileName" to fileName,
                "extension" to ".pdf",
                "fileSizeBytes" to fileSize,
                "modifiedAtMs" to modifiedMs,
                "extractionSource" to "filenameOnly",
                "rawText" to "",
                "titleLines" to emptyList<String>(),
                "headings" to emptyList<String>(),
                "ocrBlocks" to emptyList<String>(),
                "pageCount" to 0,
                "isTruncated" to false,
                "isEncrypted" to true,
                "isUnsupported" to false,
                "warningMessage" to (se.message ?: "PDF requires a password."),
            )
        } catch (t: Throwable) {
            Log.w(TAG, "PDF render OCR fallback for $fileName: ${t.message}")
            return pdfFallbackMap(
                sourcePath, fileName, fileSize, modifiedMs,
                rawText = embedded.text,
                warning = "PDF content could not be rendered (${t.javaClass.simpleName}).",
            )
        } finally {
            try {
                renderer?.close()
            } catch (_: Exception) {}
            try {
                pfd?.close()
            } catch (_: Exception) {}
        }
    }

    private fun pdfFallbackMap(
        sourcePath: String,
        fileName: String,
        fileSize: Long,
        modifiedMs: Long,
        rawText: String,
        warning: String?,
    ): Map<String, Any?> = mapOf(
        "sourcePath" to sourcePath,
        "fileName" to fileName,
        "extension" to ".pdf",
        "fileSizeBytes" to fileSize,
        "modifiedAtMs" to modifiedMs,
        "extractionSource" to if (rawText.isNotBlank()) "pdfEmbeddedText" else "filenameOnly",
        "rawText" to rawText,
        "titleLines" to emptyList<String>(),
        "headings" to emptyList<String>(),
        "ocrBlocks" to emptyList<String>(),
        "pageCount" to 0,
        "isTruncated" to false,
        "isEncrypted" to false,
        "isUnsupported" to false,
        "warningMessage" to warning,
    )

    private fun openPdfDescriptor(file: File, sourceUri: String?): ParcelFileDescriptor? {
        if (file.exists()) {
            return ParcelFileDescriptor.open(file, ParcelFileDescriptor.MODE_READ_ONLY)
        }
        if (!sourceUri.isNullOrBlank()) {
            return context.contentResolver.openFileDescriptor(Uri.parse(sourceUri), "r")
        }
        return null
    }

    private fun decodeOrientedBitmap(
        file: File,
        sourceUri: String?,
        maxDim: Int,
    ): Bitmap? {
        val orientation = readExifOrientation(file, sourceUri)
        val boundsOpts = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        openStream(file, sourceUri)?.use { BitmapFactory.decodeStream(it, null, boundsOpts) }
        if (boundsOpts.outWidth <= 0 || boundsOpts.outHeight <= 0) return null

        var sampleSize = 1
        val maxSide = max(boundsOpts.outWidth, boundsOpts.outHeight)
        while ((maxSide / sampleSize) > maxDim * 2) {
            sampleSize *= 2
        }

        val decodeOpts = BitmapFactory.Options().apply {
            inSampleSize = sampleSize
            inPreferredConfig = Bitmap.Config.ARGB_8888
        }
        var bitmap = openStream(file, sourceUri)?.use {
            BitmapFactory.decodeStream(it, null, decodeOpts)
        } ?: return null

        val matrix = Matrix()
        var needsTransform = false
        when (orientation) {
            ExifInterface.ORIENTATION_ROTATE_90 -> {
                matrix.postRotate(90f)
                needsTransform = true
            }
            ExifInterface.ORIENTATION_ROTATE_180 -> {
                matrix.postRotate(180f)
                needsTransform = true
            }
            ExifInterface.ORIENTATION_ROTATE_270 -> {
                matrix.postRotate(270f)
                needsTransform = true
            }
            ExifInterface.ORIENTATION_FLIP_HORIZONTAL -> {
                matrix.preScale(-1f, 1f)
                needsTransform = true
            }
            ExifInterface.ORIENTATION_FLIP_VERTICAL -> {
                matrix.preScale(1f, -1f)
                needsTransform = true
            }
        }

        if (max(bitmap.width, bitmap.height) > maxDim) {
            val scale = maxDim.toFloat() / max(bitmap.width, bitmap.height)
            matrix.postScale(scale, scale)
            needsTransform = true
        }

        if (needsTransform) {
            val transformed = Bitmap.createBitmap(
                bitmap, 0, 0, bitmap.width, bitmap.height, matrix, true,
            )
            if (transformed != bitmap) {
                bitmap.recycle()
                bitmap = transformed
            }
        }
        return bitmap
    }

    private fun readExifOrientation(file: File, sourceUri: String?): Int {
        return try {
            openStream(file, sourceUri)?.use {
                ExifInterface(it).getAttributeInt(
                    ExifInterface.TAG_ORIENTATION,
                    ExifInterface.ORIENTATION_NORMAL,
                )
            } ?: ExifInterface.ORIENTATION_NORMAL
        } catch (_: Exception) {
            ExifInterface.ORIENTATION_NORMAL
        }
    }

    private fun openStream(file: File, sourceUri: String?): InputStream? {
        if (file.exists()) return FileInputStream(file)
        if (!sourceUri.isNullOrBlank()) {
            return context.contentResolver.openInputStream(Uri.parse(sourceUri))
        }
        return null
    }

    private suspend fun runTextRecognition(bitmap: Bitmap): Text {
        val image = InputImage.fromBitmap(bitmap, 0)
        return suspendCancellableCoroutine { cont ->
            recognizer.process(image)
                .addOnSuccessListener { result ->
                    if (cont.isActive) cont.resume(result)
                }
                .addOnFailureListener { e ->
                    if (cont.isActive) {
                        cont.resumeWith(Result.failure(e))
                    }
                }
        }
    }

    private data class ParsedOcr(
        val rawText: String,
        val titleLines: List<String>,
        val headings: List<String>,
        val blocks: List<String>,
        val truncated: Boolean,
    )

    private fun parseOcrStructure(
        visionText: Text,
        imageHeight: Int,
        maxChars: Int,
    ): ParsedOcr {
        val statusBarCutoffPx = (imageHeight * 0.055f).toInt()
        val rawLines = mutableListOf<Triple<String, Int, Int>>() // text, height, top

        for (block in visionText.textBlocks) {
            for (line in block.lines) {
                val box = line.boundingBox
                val text = line.text.trim()
                if (text.length < 2) continue
                // Skip portrait top-edge status bar icons / clock / battery noise.
                if (box != null && box.top < statusBarCutoffPx && STATUS_BAR_NOISE.matches(text)) {
                    continue
                }
                val h = box?.height() ?: 12
                val top = box?.top ?: 0
                rawLines.add(Triple(text, h, top))
            }
        }

        val sb = StringBuilder()
        var truncated = false
        for ((text, _, _) in rawLines) {
            if (sb.length + text.length + 1 > maxChars) {
                truncated = true
                break
            }
            sb.append(text).append('\n')
        }

        // Prominent headings: lines near the upper half with larger font bounding height.
        val avgHeight = if (rawLines.isNotEmpty()) {
            rawLines.map { it.second }.average()
        } else 16.0
        val titleLines = rawLines
            .filter { it.third < (imageHeight * 0.45f) && it.second >= avgHeight * 0.95 }
            .sortedByDescending { it.second }
            .map { it.first }
            .distinct()
            .take(3)

        val headings = rawLines
            .take(8)
            .map { it.first }
            .distinct()

        return ParsedOcr(
            rawText = sb.toString().trim(),
            titleLines = titleLines,
            headings = headings,
            blocks = visionText.textBlocks.take(12).map { it.text.trim() }.filter { it.isNotEmpty() },
            truncated = truncated,
        )
    }

    private data class EmbeddedPdfResult(
        val text: String,
        val isEncrypted: Boolean,
        val estimatedPages: Int,
        val truncated: Boolean,
    )

    /**
     * Fast, bounded ASCII/FlateDecode PDF content stream scanner without heavy external
     * native libraries. Falls back cleanly to Android PdfRenderer + OCR when needed.
     */
    private fun tryExtractEmbeddedPdfText(
        file: File,
        sourceUri: String?,
        maxChars: Int,
    ): EmbeddedPdfResult {
        return try {
            val stream = openStream(file, sourceUri) ?: return EmbeddedPdfResult("", false, 0, false)
            val bytes = stream.use { input ->
                val out = ByteArrayOutputStream()
                val buf = ByteArray(16 * 1024)
                var total = 0
                while (total < MAX_PDF_BYTES_TO_SCAN) {
                    val read = input.read(buf, 0, min(buf.size, MAX_PDF_BYTES_TO_SCAN - total))
                    if (read <= 0) break
                    out.write(buf, 0, read)
                    total += read
                }
                out.toByteArray()
            }

            val latin1 = String(bytes, Charsets.ISO_8859_1)
            val isEncrypted = latin1.contains("/Encrypt ")
            if (isEncrypted) {
                return EmbeddedPdfResult("", true, 0, false)
            }

            val pageCount = Regex("""/Type\s*/Page\b""").findAll(latin1).count()
            val outText = StringBuilder()

            // Inspect up to 16 stream..endstream blocks cleanly.
            var searchFrom = 0
            var inspectedStreams = 0
            while (inspectedStreams < 16 && outText.length < maxChars) {
                val startMarker = latin1.indexOf("stream", searchFrom)
                if (startMarker < 0) break
                var contentStart = startMarker + 6
                if (contentStart < bytes.size && bytes[contentStart] == '\r'.code.toByte()) contentStart++
                if (contentStart < bytes.size && bytes[contentStart] == '\n'.code.toByte()) contentStart++
                val endMarker = latin1.indexOf("endstream", contentStart)
                if (endMarker < 0) break
                searchFrom = endMarker + 9
                inspectedStreams++

                val headerWindow = latin1.substring(max(0, startMarker - 180), startMarker)
                val rawLen = endMarker - contentStart
                if (rawLen <= 0 || rawLen > 512 * 1024) continue

                val streamContent = if (headerWindow.contains("/FlateDecode")) {
                    inflateBounded(bytes, contentStart, rawLen, 128 * 1024)
                } else {
                    String(bytes, contentStart, rawLen, Charsets.ISO_8859_1)
                }

                if (streamContent.isNotEmpty()) {
                    extractPdfTextOperators(streamContent, outText, maxChars)
                }
            }

            EmbeddedPdfResult(
                text = outText.toString().trim(),
                isEncrypted = false,
                estimatedPages = pageCount,
                truncated = outText.length >= maxChars,
            )
        } catch (_: Throwable) {
            EmbeddedPdfResult("", false, 0, false)
        }
    }

    private fun inflateBounded(
        data: ByteArray,
        offset: Int,
        length: Int,
        maxOutputBytes: Int,
    ): String {
        val inflater = Inflater()
        return try {
            inflater.setInput(data, offset, length)
            val out = ByteArrayOutputStream()
            val buf = ByteArray(4096)
            while (!inflater.finished() && out.size() < maxOutputBytes) {
                val count = inflater.inflate(buf)
                if (count == 0) {
                    if (inflater.needsInput() || inflater.needsDictionary()) break
                }
                out.write(buf, 0, count)
            }
            String(out.toByteArray(), Charsets.ISO_8859_1)
        } catch (_: Throwable) {
            ""
        } finally {
            inflater.end()
        }
    }

    private fun extractPdfTextOperators(
        streamText: String,
        out: StringBuilder,
        maxChars: Int,
    ) {
        // Match PDF literal text strings in Tj / TJ operators while ignoring binary garbage.
        val literalRegex = Regex("""\(([^()\\]*(?:\\.[^()\\]*)*)\)\s*(?:Tj|'|")""")
        for (match in literalRegex.findAll(streamText)) {
            if (out.length >= maxChars) break
            val decoded = unescapePdfString(match.groupValues[1])
            if (isReadablePdfFragment(decoded)) {
                out.append(decoded).append('\n')
            }
        }

        val tjArrayRegex = Regex("""\[([^\]]{1,600})\]\s*TJ""")
        for (match in tjArrayRegex.findAll(streamText)) {
            if (out.length >= maxChars) break
            val inner = match.groupValues[1]
            val lineBuf = StringBuilder()
            for (part in Regex("""\(([^()\\]*(?:\\.[^()\\]*)*)\)""").findAll(inner)) {
                lineBuf.append(unescapePdfString(part.groupValues[1]))
            }
            val line = lineBuf.toString().trim()
            if (isReadablePdfFragment(line)) {
                out.append(line).append('\n')
            }
        }
    }

    private fun unescapePdfString(raw: String): String {
        return raw
            .replace("""\(""", "(")
            .replace("""\)""", ")")
            .replace("""\\""", "\\")
            .replace("""\n""", "\n")
            .replace("""\r""", " ")
            .replace("""\t""", " ")
            .trim()
    }

    private fun isReadablePdfFragment(text: String): Boolean {
        if (text.length < 2) return false
        val printable = text.count { it.isLetterOrDigit() || it in " .,:-/()&@" }
        return printable.toDouble() / text.length >= 0.72
    }
}
