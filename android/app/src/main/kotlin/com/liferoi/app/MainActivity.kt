package com.liferoi.app

import android.app.AppOpsManager
import android.app.usage.UsageStatsManager
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Process
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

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
}
