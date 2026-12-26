package com.ordo.android

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import org.json.JSONObject
import java.io.File
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import java.util.TimeZone
import kotlin.math.abs
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt

internal class PhotoOperations(private val context: Context) {

    private val cacheLock = Any()
    private var memoryCache: JSONObject? = null

    private fun cacheFile(): File = File(context.cacheDir, "ordo_photo_fp_cache.json")

    private fun loadCacheLocked(): JSONObject {
        memoryCache?.let { return it }
        val file = cacheFile()
        val parsed = if (file.exists() && file.length() > 0L) {
            try {
                JSONObject(file.readText())
            } catch (_: Exception) {
                JSONObject()
            }
        } else {
            JSONObject()
        }
        memoryCache = parsed
        return parsed
    }

    private fun persistCacheLocked(cache: JSONObject) {
        try {
            if (cache.length() > 10000) {
                // Keep bounded size by trimming oldest inserted keys beyond 8000 entries.
                val trimmed = JSONObject()
                val keys = cache.keys().asSequence().toList().takeLast(8000)
                for (k in keys) {
                    trimmed.put(k, cache.opt(k))
                }
                memoryCache = trimmed
            }
            val active = memoryCache ?: cache
            val file = cacheFile()
            val tmp = File(file.parentFile, ".ordo_fp_cache_tmp.json")
            tmp.writeText(active.toString())
            if (!tmp.renameTo(file)) {
                tmp.copyTo(file, overwrite = true)
                tmp.delete()
            }
        } catch (_: Exception) {
            // Cache persistence is best-effort.
        }
    }

    fun analyzePhotosBatch(paths: List<String>): List<Map<String, Any>> {
        if (paths.isEmpty()) return emptyList()
        val results = ArrayList<Map<String, Any>>(paths.size)
        var cacheDirty = false

        val isoFormat = SimpleDateFormat("yyyy-MM-dd'T'HH:mm:ss.SSS'Z'", Locale.US).apply {
            timeZone = TimeZone.getTimeZone("UTC")
        }

        for (rawPath in paths) {
            val file = File(rawPath)
            if (!file.exists() || !file.isFile) continue
            val lastModified = file.lastModified()
            val sizeBytes = file.length()
            if (sizeBytes <= 0L) continue

            var cachedEntry: JSONObject? = null
            synchronized(cacheLock) {
                val cache = loadCacheLocked()
                val candidate = cache.optJSONObject(rawPath)
                if (candidate != null &&
                    candidate.optLong("lastModified", -1L) == lastModified &&
                    candidate.optLong("sizeBytes", -1L) == sizeBytes
                ) {
                    cachedEntry = candidate
                }
            }

            val cached = cachedEntry
            val fpData = if (cached != null) {
                cached
            } else {
                val computed = computeFingerprint(file) ?: continue
                computed.put("lastModified", lastModified)
                computed.put("sizeBytes", sizeBytes)
                synchronized(cacheLock) {
                    val cache = loadCacheLocked()
                    cache.put(rawPath, computed)
                }
                cacheDirty = true
                computed
            }

            results.add(
                mapOf(
                    "path" to file.absolutePath,
                    "name" to file.name,
                    "sizeBytes" to sizeBytes,
                    "modifiedAt" to isoFormat.format(Date(lastModified)),
                    "width" to fpData.optInt("width", 0),
                    "height" to fpData.optInt("height", 0),
                    "dHash64Hex" to fpData.optString("dHash64Hex", "0"),
                    "sharpnessScore" to fpData.optDouble("sharpnessScore", 0.0),
                    "edgeDensity" to fpData.optDouble("edgeDensity", 1.0),
                    "parentFolder" to (file.parent ?: ""),
                ),
            )
        }

        if (cacheDirty) {
            synchronized(cacheLock) {
                persistCacheLocked(loadCacheLocked())
            }
        }
        return results
    }

    private fun computeFingerprint(file: File): JSONObject? {
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeFile(file.absolutePath, bounds)
        val origW = bounds.outWidth
        val origH = bounds.outHeight
        if (origW <= 0 || origH <= 0) return null

        val sampleSize = calculateInSampleSize(origW, origH, 256)
        val decodeOpts = BitmapFactory.Options().apply {
            inSampleSize = sampleSize
            inPreferredConfig = Bitmap.Config.ARGB_8888
        }

        var decoded: Bitmap? = null
        try {
            decoded = BitmapFactory.decodeFile(file.absolutePath, decodeOpts) ?: return null
            val dHashHex = computeDHash64Hex(decoded)
            val (sharpness, edgeDensity) = computeLaplacianMetrics(decoded)
            return JSONObject().apply {
                put("width", origW)
                put("height", origH)
                put("dHash64Hex", dHashHex)
                put("sharpnessScore", sharpness)
                put("edgeDensity", edgeDensity)
            }
        } catch (_: Throwable) {
            return null
        } finally {
            decoded?.recycle()
        }
    }

    private fun computeDHash64Hex(bitmap: Bitmap): String {
        val scaled = Bitmap.createScaledBitmap(bitmap, 9, 8, true)
        try {
            val pixels = IntArray(9 * 8)
            scaled.getPixels(pixels, 0, 9, 0, 0, 9, 8)
            val lum = DoubleArray(9 * 8)
            for (i in pixels.indices) {
                val c = pixels[i]
                val r = (c ushr 16) and 0xFF
                val g = (c ushr 8) and 0xFF
                val b = c and 0xFF
                lum[i] = 0.299 * r + 0.587 * g + 0.114 * b
            }
            var hash = 0L
            var bit = 0
            for (y in 0 until 8) {
                val rowOffset = y * 9
                for (x in 0 until 8) {
                    if (lum[rowOffset + x] > lum[rowOffset + x + 1]) {
                        hash = hash or (1L shl bit)
                    }
                    bit++
                }
            }
            return java.lang.Long.toHexString(hash)
        } finally {
            if (scaled !== bitmap && !scaled.isRecycled) {
                scaled.recycle()
            }
        }
    }

    private fun computeLaplacianMetrics(bitmap: Bitmap): Pair<Double, Double> {
        val side = 128
        val cropDim = min(bitmap.width, bitmap.height).coerceAtLeast(1)
        val startX = ((bitmap.width - cropDim) / 2).coerceAtLeast(0)
        val startY = ((bitmap.height - cropDim) / 2).coerceAtLeast(0)

        var cropped: Bitmap? = null
        var scaled: Bitmap? = null
        try {
            cropped = Bitmap.createBitmap(bitmap, startX, startY, cropDim, cropDim)
            scaled = if (cropDim == side) cropped else Bitmap.createScaledBitmap(cropped, side, side, true)

            val pixels = IntArray(side * side)
            scaled.getPixels(pixels, 0, side, 0, 0, side, side)
            val gray = DoubleArray(side * side)
            for (i in pixels.indices) {
                val c = pixels[i]
                val r = (c ushr 16) and 0xFF
                val g = (c ushr 8) and 0xFF
                val b = c and 0xFF
                gray[i] = 0.299 * r + 0.587 * g + 0.114 * b
            }

            val interiorCount = (side - 2) * (side - 2)
            var sum = 0.0
            var sumSq = 0.0
            var edgeCount = 0

            for (y in 1 until side - 1) {
                val row = y * side
                for (x in 1 until side - 1) {
                    val idx = row + x
                    val lap = gray[idx - side] +
                        gray[idx + side] +
                        gray[idx - 1] +
                        gray[idx + 1] -
                        4.0 * gray[idx]
                    sum += lap
                    sumSq += lap * lap
                    if (abs(lap) > 12.0) {
                        edgeCount++
                    }
                }
            }

            val mean = sum / interiorCount
            val variance = max(0.0, (sumSq / interiorCount) - (mean * mean))
            val edgeDensity = edgeCount.toDouble() / interiorCount.toDouble()
            return Pair((variance * 10.0).roundToInt() / 10.0, edgeDensity)
        } finally {
            if (scaled != null && scaled !== cropped && scaled !== bitmap && !scaled.isRecycled) {
                scaled.recycle()
            }
            if (cropped != null && cropped !== bitmap && !cropped.isRecycled) {
                cropped.recycle()
            }
        }
    }

    private fun calculateInSampleSize(width: Int, height: Int, targetMaxDim: Int): Int {
        var inSampleSize = 1
        val longEdge = max(width, height)
        if (longEdge > targetMaxDim) {
            while ((longEdge / (inSampleSize * 2)) >= targetMaxDim) {
                inSampleSize *= 2
            }
        }
        return inSampleSize.coerceAtLeast(1)
    }
}
