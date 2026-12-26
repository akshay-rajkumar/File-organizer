package com.ordo.android

import android.Manifest
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Rect
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.core.app.ActivityCompat
import kotlin.math.roundToInt
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.embedding.engine.plugins.activity.ActivityAware
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.PluginRegistry
import androidx.media3.common.util.UnstableApi
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.Semaphore
import kotlinx.coroutines.sync.withPermit
import kotlinx.coroutines.withContext

/**
 * Native Android storage & MANAGE_EXTERNAL_STORAGE helper plugin on
 * `MethodChannel("com.ordo.android/storage")`.
 */
@UnstableApi
class OrdoAndroidPlugin :
    FlutterPlugin,
    MethodChannel.MethodCallHandler,
    EventChannel.StreamHandler,
    ActivityAware,
    PluginRegistry.RequestPermissionsResultListener {

    companion object {
        private const val CHANNEL_NAME = "com.ordo.android/storage"
        private const val PROGRESS_CHANNEL_NAME = "com.ordo.android/media_progress"
        private const val REQUEST_CODE_LEGACY_STORAGE = 41031
    }

    private lateinit var channel: MethodChannel
    private lateinit var progressChannel: EventChannel
    private lateinit var appContext: Context
    private lateinit var storageOps: StorageOperations
    private lateinit var photoOps: PhotoOperations
    private lateinit var compressionOps: MediaCompressionOperations

    private val ioScope = CoroutineScope(SupervisorJob() + Dispatchers.IO)

    private lateinit var cachedDeviceProfile: Map<String, Any>
    private lateinit var thumbSemaphore: Semaphore

    private var activityBinding: ActivityPluginBinding? = null
    private var pendingPermissionResult: MethodChannel.Result? = null
    private var progressSink: EventChannel.EventSink? = null

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        appContext = binding.applicationContext
        storageOps = StorageOperations(appContext)
        photoOps = PhotoOperations(appContext)
        compressionOps = MediaCompressionOperations(appContext)
        cachedDeviceProfile = storageOps.getDevicePerformanceProfile()
        val permits = if (cachedDeviceProfile["tier"] == "high") 3 else 2
        thumbSemaphore = Semaphore(permits)
        ioScope.launch { storageOps.pruneVideoThumbnailCache() }

        channel = MethodChannel(binding.binaryMessenger, CHANNEL_NAME)
        channel.setMethodCallHandler(this)
        progressChannel = EventChannel(binding.binaryMessenger, PROGRESS_CHANNEL_NAME)
        progressChannel.setStreamHandler(this)
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        channel.setMethodCallHandler(null)
        progressChannel.setStreamHandler(null)
        progressSink = null
        compressionOps.cancelVideoCompression()
        ioScope.cancel()
    }

    override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
        progressSink = events
    }

    override fun onCancel(arguments: Any?) {
        progressSink = null
    }

    override fun onAttachedToActivity(binding: ActivityPluginBinding) {
        activityBinding = binding
        binding.addRequestPermissionsResultListener(this)
    }

    override fun onDetachedFromActivityForConfigChanges() {
        activityBinding?.removeRequestPermissionsResultListener(this)
        activityBinding = null
    }

    override fun onReattachedToActivityForConfigChanges(binding: ActivityPluginBinding) {
        activityBinding = binding
        binding.addRequestPermissionsResultListener(this)
    }

    override fun onDetachedFromActivity() {
        activityBinding?.removeRequestPermissionsResultListener(this)
        activityBinding = null
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "hasAllFilesAccess" -> result.success(storageOps.hasAllFilesAccess())
            "getDevicePerformanceProfile" -> result.success(cachedDeviceProfile)
            "requestAllFilesAccess" -> handleRequestAllFilesAccess(result)
            "getStandardDirectories" -> {
                ioScope.launch {
                    val dirs = storageOps.getStandardDirectories()
                    withContext(Dispatchers.Main) {
                        result.success(dirs)
                    }
                }
            }
            "scanMediaFiles" -> {
                val paths = call.argument<List<String>>("paths") ?: emptyList()
                ioScope.launch {
                    val scannedCount = storageOps.scanMediaFiles(paths)
                    withContext(Dispatchers.Main) {
                        result.success(scannedCount)
                    }
                }
            }
            "notifyFilesMoved" -> {
                val rawMoves = call.argument<List<Map<String, Any?>>>("moves") ?: emptyList()
                val pairs = rawMoves.mapNotNull { m ->
                    val oldPath = (m["oldPath"] as? String)?.trim() ?: ""
                    val newPath = (m["newPath"] as? String)?.trim() ?: ""
                    if (oldPath.isEmpty() && newPath.isEmpty()) null else Pair(oldPath, newPath)
                }
                ioScope.launch {
                    val syncedCount = storageOps.notifyFilesMoved(pairs)
                    withContext(Dispatchers.Main) {
                        result.success(syncedCount)
                    }
                }
            }
            "setSwipeGestureExclusionRects" -> {
                val activity = activityBinding?.activity
                val decorView = activity?.window?.decorView
                if (decorView == null) {
                    result.success(false)
                    return
                }
                val rawRects = call.argument<List<Map<String, Any?>>>("rects") ?: emptyList()
                if (rawRects.isEmpty()) {
                    decorView.systemGestureExclusionRects = emptyList()
                    result.success(true)
                    return
                }
                val density = appContext.resources.displayMetrics.density
                val maxBandPx = (200f * density).roundToInt().coerceAtLeast(1)
                val rects = rawRects.mapNotNull { r ->
                    val left = (r["left"] as? Number)?.toDouble()?.roundToInt() ?: return@mapNotNull null
                    val top = (r["top"] as? Number)?.toDouble()?.roundToInt() ?: return@mapNotNull null
                    val right = (r["right"] as? Number)?.toDouble()?.roundToInt() ?: return@mapNotNull null
                    val bottom = (r["bottom"] as? Number)?.toDouble()?.roundToInt() ?: return@mapNotNull null
                    if (right <= left || bottom <= top) return@mapNotNull null
                    val height = bottom - top
                    val clampedTop: Int
                    val clampedBottom: Int
                    if (height > maxBandPx) {
                        val mid = (top + bottom) / 2
                        clampedTop = mid - (maxBandPx / 2)
                        clampedBottom = clampedTop + maxBandPx
                    } else {
                        clampedTop = top
                        clampedBottom = bottom
                    }
                    Rect(left.coerceAtLeast(0), clampedTop.coerceAtLeast(0), right.coerceAtLeast(0), clampedBottom.coerceAtLeast(0))
                }
                decorView.systemGestureExclusionRects = rects
                result.success(true)
            }
            "getStorageStats" -> {
                ioScope.launch {
                    try {
                        val stats = storageOps.getStorageStats()
                        withContext(Dispatchers.Main) {
                            result.success(stats)
                        }
                    } catch (e: Exception) {
                        withContext(Dispatchers.Main) {
                            result.error("STATFS_FAILED", e.message, null)
                        }
                    }
                }
            }
            "openSystemStorageSettings" -> handleOpenSystemStorageSettings(result)
            "notifyFilesDeleted" -> {
                val paths = call.argument<List<String>>("paths") ?: emptyList()
                ioScope.launch {
                    val refreshedCount = storageOps.scanMediaFiles(paths)
                    withContext(Dispatchers.Main) {
                        result.success(refreshedCount)
                    }
                }
            }
            "openFileWith" -> {
                val path = call.argument<String>("path")?.trim()
                val mimeType = call.argument<String>("mimeType")
                if (path.isNullOrEmpty()) {
                    result.error("INVALID_ARGS", "Path cannot be empty.", null)
                    return
                }
                ioScope.launch {
                    when (val outcome = storageOps.openFileWith(path, mimeType)) {
                        OpenFileOutcome.Opened -> withContext(Dispatchers.Main) {
                            result.success(true)
                        }
                        is OpenFileOutcome.Error -> withContext(Dispatchers.Main) {
                            result.error(outcome.code, outcome.message, null)
                        }
                    }
                }
            }
            "getVideoThumbnail" -> {
                val path = call.argument<String>("path")?.trim()
                val maxSize = call.argument<Int>("maxSize") ?: 320
                if (path.isNullOrEmpty()) {
                    result.success(null)
                    return
                }
                ioScope.launch {
                    val thumb = thumbSemaphore.withPermit {
                        storageOps.getVideoThumbnail(path, maxSize)
                    }
                    withContext(Dispatchers.Main) {
                        result.success(thumb)
                    }
                }
            }
            "analyzePhotosBatch" -> {
                val paths = call.argument<List<String>>("paths") ?: emptyList()
                ioScope.launch {
                    val fps = photoOps.analyzePhotosBatch(paths)
                    withContext(Dispatchers.Main) {
                        result.success(fps)
                    }
                }
            }
            "compressImage" -> {
                val sourcePath = call.argument<String>("sourcePath")?.trim() ?: ""
                val maxDimension = call.argument<Int>("maxDimension") ?: 1920
                val quality = call.argument<Int>("quality") ?: 80
                val outputFormat = call.argument<String>("outputFormat") ?: "keepOriginal"
                val saveMode = call.argument<String>("saveMode") ?: "saveCopy"
                ioScope.launch {
                    val res = compressionOps.compressImage(
                        sourcePath = sourcePath,
                        maxDimension = maxDimension,
                        quality = quality,
                        outputFormat = outputFormat,
                        saveMode = saveMode,
                    )
                    withContext(Dispatchers.Main) {
                        result.success(res)
                    }
                }
            }
            "compressVideo" -> {
                val sourcePath = call.argument<String>("sourcePath")?.trim() ?: ""
                val maxHeight = call.argument<Int>("maxHeight") ?: 720
                val targetBitrateBps = call.argument<Int>("targetBitrateBps") ?: 2200000
                val saveMode = call.argument<String>("saveMode") ?: "saveCopy"
                compressionOps.startVideoCompression(
                    sourcePath = sourcePath,
                    maxHeight = maxHeight,
                    targetBitrateBps = targetBitrateBps,
                    saveMode = saveMode,
                    onProgress = { pct ->
                        progressSink?.success(
                            mapOf(
                                "type" to "video_progress",
                                "sourcePath" to sourcePath,
                                "progress" to pct,
                            ),
                        )
                    },
                    onFinished = { res ->
                        result.success(res)
                    },
                )
            }
            "cancelVideoCompression" -> {
                result.success(compressionOps.cancelVideoCompression())
            }
            else -> result.notImplemented()
        }
    }

    private fun handleRequestAllFilesAccess(result: MethodChannel.Result) {
        if (storageOps.hasAllFilesAccess()) {
            result.success(true)
            return
        }

        val activity = activityBinding?.activity
        if (activity == null) {
            result.error("NO_ACTIVITY", "Cannot open settings without an active Activity", null)
            return
        }

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            if (launchFirstIntent(activity, storageOps.buildAllFilesAccessIntents())) {
                result.success(true)
            } else {
                result.error("INTENT_FAILED", "Could not open All Files Access system settings.", null)
            }
            return
        }

        if (pendingPermissionResult != null) {
            result.error("PERMISSION_IN_PROGRESS", "Storage permission prompt already active", null)
            return
        }
        pendingPermissionResult = result
        ActivityCompat.requestPermissions(
            activity,
            arrayOf(
                Manifest.permission.READ_EXTERNAL_STORAGE,
                Manifest.permission.WRITE_EXTERNAL_STORAGE,
            ),
            REQUEST_CODE_LEGACY_STORAGE,
        )
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ): Boolean {
        if (requestCode != REQUEST_CODE_LEGACY_STORAGE) return false
        val pending = pendingPermissionResult ?: return false
        pendingPermissionResult = null
        val granted = grantResults.isNotEmpty() &&
            grantResults.all { it == PackageManager.PERMISSION_GRANTED } &&
            storageOps.hasAllFilesAccess()
        if (!granted) {
            val activity = activityBinding?.activity
            if (activity != null &&
                !ActivityCompat.shouldShowRequestPermissionRationale(
                    activity,
                    Manifest.permission.WRITE_EXTERNAL_STORAGE,
                )
            ) {
                val appSettingsIntent = Intent(
                    Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                    Uri.parse("package:${appContext.packageName}"),
                )
                launchFirstIntent(activity, listOf(appSettingsIntent))
            }
        }
        pending.success(granted)
        return true
    }

    private fun handleOpenSystemStorageSettings(result: MethodChannel.Result) {
        val activity = activityBinding?.activity
        if (activity == null) {
            result.error("NO_ACTIVITY", "Cannot open storage settings without an active Activity", null)
            return
        }
        val opened = launchFirstIntent(activity, storageOps.buildSystemStorageSettingsIntents())
        if (opened) {
            result.success(true)
        } else {
            result.error("INTENT_FAILED", "Could not open system storage settings.", null)
        }
    }

    private fun launchFirstIntent(context: Context, intents: List<Intent>): Boolean {
        for (intent in intents) {
            try {
                context.startActivity(intent)
                return true
            } catch (_: Exception) {
                // Fall through to the next fallback Intent.
            }
        }
        return false
    }
}
