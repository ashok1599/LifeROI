package com.liferoi.app

import android.app.Activity
import android.app.AppOpsManager
import android.app.usage.UsageStatsManager
import android.content.Context
import android.content.Intent
import android.net.ConnectivityManager
import android.net.NetworkCapabilities
import android.net.Uri
import android.net.wifi.WifiManager
import android.os.Build
import android.os.Process
import android.provider.MediaStore
import android.provider.Settings
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterFragmentActivity() {
    private var pendingAction: String? = null
    private var deepLinkChannel: MethodChannel? = null
    private var pendingCameraResult: MethodChannel.Result? = null
    private var pendingPhotoPath: String? = null

    companion object {
        private const val REQ_CAPTURE_PHOTO = 9042
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        val action = intent.getStringExtra("liferoi_action")
        if (!action.isNullOrBlank()) {
            pendingAction = action
            deepLinkChannel?.invokeMethod("onAction", action)
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        pendingAction = intent?.getStringExtra("liferoi_action")

        deepLinkChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "com.liferoi.app/deep_link"
        ).apply {
            setMethodCallHandler { call, result ->
                if (call.method == "consumePendingAction") {
                    val action = pendingAction
                    pendingAction = null
                    result.success(action)
                } else {
                    result.notImplemented()
                }
            }
        }

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "com.liferoi.app/wifi"
        ).setMethodCallHandler { call, result ->
            if (call.method == "getCurrentSsid") {
                result.success(getConnectedWifiSsid())
            } else {
                result.notImplemented()
            }
        }

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "com.liferoi.app/camera"
        ).setMethodCallHandler { call, result ->
            if (call.method == "capturePhoto") {
                launchCameraCapture(result)
            } else {
                result.notImplemented()
            }
        }

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "com.liferoi.app/widget"
        ).setMethodCallHandler { call, result ->
            if (call.method == "refresh") {
                LifeRoiWidgetProvider.refreshAll(applicationContext)
                result.success(true)
            } else {
                result.notImplemented()
            }
        }

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "com.liferoi.app/usage"
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "hasPermission" -> result.success(hasUsageStatsPermission())
                "openSettings" -> {
                    val launched = tryStartUsageSettings(withPackage = true) ||
                        tryStartUsageSettings(withPackage = false)
                    result.success(launched)
                }
                "getSocialMinutesToday" -> {
                    if (!hasUsageStatsPermission()) {
                        result.success(null)
                    } else {
                        result.success(querySocialMinutesLast24h())
                    }
                }
                else -> result.notImplemented()
            }
        }

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "com.liferoi.app/updater"
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "getInstalledVersion" -> {
                    try {
                        val info = packageManager.getPackageInfo(packageName, 0)
                        val versionCode = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                            info.longVersionCode
                        } else {
                            @Suppress("DEPRECATION")
                            info.versionCode.toLong()
                        }
                        result.success(
                            mapOf(
                                "versionName" to (info.versionName ?: "1.0.0"),
                                "versionCode" to versionCode
                            )
                        )
                    } catch (e: Exception) {
                        result.success(mapOf("versionName" to "1.0.0", "versionCode" to 1L))
                    }
                }
                "installApk" -> {
                    val path = call.argument<String>("path")
                    if (path.isNullOrBlank()) {
                        result.success("error:Missing APK path")
                        return@setMethodCallHandler
                    }
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
                        !packageManager.canRequestPackageInstalls()
                    ) {
                        try {
                            val permIntent = Intent(
                                Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                                Uri.parse("package:$packageName")
                            ).apply {
                                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            }
                            startActivity(permIntent)
                        } catch (_: Exception) {}
                        result.success("needs_permission")
                        return@setMethodCallHandler
                    }
                    try {
                        val file = File(path)
                        if (!file.exists()) {
                            result.success("error:Downloaded APK not found")
                            return@setMethodCallHandler
                        }
                        val uri = FileProvider.getUriForFile(
                            this,
                            "$packageName.fileprovider",
                            file
                        )
                        val intent = Intent(Intent.ACTION_VIEW).apply {
                            setDataAndType(uri, "application/vnd.android.package-archive")
                            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                        }
                        startActivity(intent)
                        result.success("launched")
                    } catch (e: Exception) {
                        result.success("error:${e.message ?: "Unable to open installer"}")
                    }
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun tryStartUsageSettings(withPackage: Boolean): Boolean {
        return try {
            val intent = Intent(Settings.ACTION_USAGE_ACCESS_SETTINGS).apply {
                if (withPackage) {
                    data = Uri.fromParts("package", packageName, null)
                }
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            startActivity(intent)
            true
        } catch (_: Exception) {
            false
        }
    }

    private fun hasUsageStatsPermission(): Boolean {
        val appOps = getSystemService(Context.APP_OPS_SERVICE) as AppOpsManager
        val mode = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            appOps.unsafeCheckOpNoThrow(
                AppOpsManager.OPSTR_GET_USAGE_STATS,
                Process.myUid(),
                packageName
            )
        } else {
            @Suppress("DEPRECATION")
            appOps.checkOpNoThrow(
                AppOpsManager.OPSTR_GET_USAGE_STATS,
                Process.myUid(),
                packageName
            )
        }
        return mode == AppOpsManager.MODE_ALLOWED
    }

    private fun querySocialMinutesLast24h(): Int {
        val usm = getSystemService(Context.USAGE_STATS_SERVICE) as UsageStatsManager
        val end = System.currentTimeMillis()
        val start = end - 24L * 60L * 60L * 1000L
        val aggregated = usm.queryAndAggregateUsageStats(start, end)
        if (aggregated.isNullOrEmpty()) return 0

        val socialPackages = setOf(
            "com.instagram.android",
            "com.zhiliaoapp.musically",
            "com.ss.android.ugc.trill",
            "com.google.android.youtube",
            "com.reddit.frontpage",
            "com.twitter.android",
            "com.twitter.android.lite",
            "com.facebook.katana",
            "com.snapchat.android"
        )

        var totalMs = 0L
        for (pkg in socialPackages) {
            val stat = aggregated[pkg]
            if (stat != null) {
                totalMs += stat.totalTimeInForeground
            }
        }
        return (totalMs / 60000L).toInt()
    }

    private fun launchCameraCapture(result: MethodChannel.Result) {
        if (pendingCameraResult != null) {
            result.success(null)
            return
        }
        try {
            val dir = File(cacheDir, "journal_photos").apply { mkdirs() }
            val photoFile = File(dir, "vibe_${System.currentTimeMillis()}.jpg")
            val uri = FileProvider.getUriForFile(
                this,
                "$packageName.fileprovider",
                photoFile
            )
            val intent = Intent(MediaStore.ACTION_IMAGE_CAPTURE).apply {
                putExtra(MediaStore.EXTRA_OUTPUT, uri)
                addFlags(Intent.FLAG_GRANT_WRITE_URI_PERMISSION)
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            }
            if (intent.resolveActivity(packageManager) == null) {
                result.success(null)
                return
            }
            pendingCameraResult = result
            pendingPhotoPath = photoFile.absolutePath
            @Suppress("DEPRECATION")
            startActivityForResult(intent, REQ_CAPTURE_PHOTO)
        } catch (_: Exception) {
            pendingCameraResult = null
            pendingPhotoPath = null
            result.success(null)
        }
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == REQ_CAPTURE_PHOTO) {
            val cb = pendingCameraResult
            val path = pendingPhotoPath
            pendingCameraResult = null
            pendingPhotoPath = null
            if (resultCode == Activity.RESULT_OK && path != null && File(path).exists()) {
                cb?.success(path)
            } else {
                if (path != null) {
                    try { File(path).delete() } catch (_: Exception) {}
                }
                cb?.success(null)
            }
        }
    }

    private fun getConnectedWifiSsid(): String? {
        return try {
            val cm = applicationContext.getSystemService(Context.CONNECTIVITY_SERVICE) as ConnectivityManager
            val network = cm.activeNetwork ?: return null
            val caps = cm.getNetworkCapabilities(network) ?: return null
            if (!caps.hasTransport(NetworkCapabilities.TRANSPORT_WIFI)) return null
            val wm = applicationContext.getSystemService(Context.WIFI_SERVICE) as WifiManager
            @Suppress("DEPRECATION")
            val info = wm.connectionInfo ?: return null
            val ssid = info.ssid?.replace("\"", "")?.trim()
            if (ssid.isNullOrEmpty() || ssid.equals("<unknown ssid>", ignoreCase = true)) {
                null
            } else {
                ssid
            }
        } catch (_: Exception) {
            null
        }
    }
}
