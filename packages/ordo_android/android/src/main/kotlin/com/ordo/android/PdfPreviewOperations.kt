package com.ordo.android

import android.content.Context
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.pdf.PdfRenderer
import android.os.ParcelFileDescriptor
import java.io.File
import java.io.FileOutputStream
import java.security.MessageDigest
import kotlin.math.max

internal class PdfPreviewOperations(private val context: Context) {

    companion object {
        private const val CACHE_DIR = "ordo_pdf_pages"
        private const val MAX_CACHE_BYTES = 40L * 1024L * 1024L
    }

    fun getPdfInfo(path: String): Map<String, Any?> {
        val file = File(path)
        if (!file.exists() || !file.isFile) {
            return mapOf(
                "ok" to false,
                "pageCount" to 0,
                "isEncrypted" to false,
                "error" to "File does not exist.",
            )
        }
        var pfd: ParcelFileDescriptor? = null
        var renderer: PdfRenderer? = null
        return try {
            pfd = ParcelFileDescriptor.open(file, ParcelFileDescriptor.MODE_READ_ONLY)
            renderer = PdfRenderer(pfd)
            val count = renderer.pageCount
            var firstAspect = 0.75
            if (count > 0) {
                var page: PdfRenderer.Page? = null
                try {
                    page = renderer.openPage(0)
                    firstAspect = page.width.toDouble() / max(1, page.height).toDouble()
                } finally {
                    try {
                        page?.close()
                    } catch (_: Exception) {}
                }
            }
            mapOf(
                "ok" to true,
                "pageCount" to count,
                "firstPageAspectRatio" to firstAspect,
                "isEncrypted" to false,
                "error" to null,
            )
        } catch (se: SecurityException) {
            mapOf(
                "ok" to false,
                "pageCount" to 0,
                "isEncrypted" to true,
                "error" to (se.message ?: "This PDF is password-protected."),
            )
        } catch (t: Throwable) {
            mapOf(
                "ok" to false,
                "pageCount" to 0,
                "isEncrypted" to false,
                "error" to "Unable to open PDF (${t.javaClass.simpleName}).",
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

    fun renderPdfPage(
        path: String,
        pageIndex: Int,
        maxWidthPx: Int,
    ): Map<String, Any?>? {
        val file = File(path)
        if (!file.exists() || !file.isFile) return null
        val boundedW = maxWidthPx.coerceIn(360, 1800)

        val cacheDir = File(context.cacheDir, CACHE_DIR)
        if (!cacheDir.exists()) cacheDir.mkdirs()

        val key = sha256Hex("${file.absolutePath}|${file.lastModified()}|$pageIndex|$boundedW").take(32)
        val outFile = File(cacheDir, "$key.png")
        if (outFile.exists() && outFile.length() > 0L) {
            outFile.setLastModified(System.currentTimeMillis())
            return mapOf(
                "imagePath" to outFile.absolutePath,
                "pageIndex" to pageIndex,
            )
        }

        var pfd: ParcelFileDescriptor? = null
        var renderer: PdfRenderer? = null
        var page: PdfRenderer.Page? = null
        var bitmap: Bitmap? = null
        return try {
            pfd = ParcelFileDescriptor.open(file, ParcelFileDescriptor.MODE_READ_ONLY)
            renderer = PdfRenderer(pfd)
            if (pageIndex < 0 || pageIndex >= renderer.pageCount) return null
            page = renderer.openPage(pageIndex)
            val scale = boundedW.toFloat() / max(1, page.width)
            val w = max(1, (page.width * scale).toInt())
            val h = max(1, (page.height * scale).toInt())
            bitmap = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888)
            Canvas(bitmap).drawColor(Color.WHITE)
            page.render(bitmap, null, null, PdfRenderer.Page.RENDER_MODE_FOR_DISPLAY)

            FileOutputStream(outFile).use { fos ->
                bitmap.compress(Bitmap.CompressFormat.PNG, 90, fos)
            }
            pruneCache(cacheDir)
            mapOf(
                "imagePath" to outFile.absolutePath,
                "pageIndex" to pageIndex,
                "width" to w,
                "height" to h,
            )
        } catch (_: Throwable) {
            if (outFile.exists()) outFile.delete()
            null
        } finally {
            bitmap?.recycle()
            try {
                page?.close()
            } catch (_: Exception) {}
            try {
                renderer?.close()
            } catch (_: Exception) {}
            try {
                pfd?.close()
            } catch (_: Exception) {}
        }
    }

    private fun pruneCache(cacheDir: File) {
        val files = cacheDir.listFiles()?.filter { it.isFile } ?: return
        var total = files.sumOf { it.length() }
        if (total <= MAX_CACHE_BYTES) return
        for (f in files.sortedBy { it.lastModified() }) {
            if (total <= MAX_CACHE_BYTES) break
            val len = f.length()
            if (f.delete()) total -= len
        }
    }

    private fun sha256Hex(raw: String): String {
        val digest = MessageDigest.getInstance("SHA-256").digest(raw.toByteArray(Charsets.UTF_8))
        return digest.joinToString("") { "%02x".format(it) }
    }
}
