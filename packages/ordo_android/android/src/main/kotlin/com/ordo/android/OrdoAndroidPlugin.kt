package com.ordo.android

import android.Manifest
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.embedding.engine.plugins.activity.ActivityAware
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.PluginRegistry
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

/**
 * Native Android storage & MANAGE_EXTERNAL_STORAGE helper plugin on
 * `MethodChannel("com.ordo.android/storage")`.
 */
class OrdoAndroidPlugin :
    FlutterPlugin,
    MethodChannel.MethodCallHandler,
    ActivityAware,
    PluginRegistry.RequestPermissionsResultListener {

    companion object {
        private const val CHANNEL_NAME = "com.ordo.android/storage"
        private const val REQUEST_CODE_LEGACY_STORAGE = 41031
    }

    private lateinit var channel: MethodChannel
    private lateinit var appContext: Context
    private lateinit var storageOps: StorageOperations

    private val ioScope = CoroutineScope(SupervisorJob() + Dispatchers.IO)

    private var activityBinding: ActivityPluginBinding? = null
    private var pendingPermissionResult: MethodChannel.Result? = null

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        appContext = binding.applicationContext
        storageOps = StorageOperations(appContext)
        channel = MethodChannel(binding.binaryMessenger, CHANNEL_NAME)
        channel.setMethodCallHandler(this)
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        channel.setMethodCallHandler(null)
        ioScope.cancel()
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
                    val thumb = storageOps.getVideoThumbnail(path, maxSize)
                    withContext(Dispatchers.Main) {
                        result.success(thumb)
                    }
                }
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
        activity.requestPermissions(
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
            grantResults.all { it == PackageManager.PERMISSION_GRANTED }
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
