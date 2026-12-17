package com.vibenova.vibenova

import android.Manifest
import android.annotation.SuppressLint
import android.app.ActivityManager
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.PowerManager
import android.provider.Settings
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    companion object {
        private const val REQ_POST_NOTIFICATIONS = 4001
    }

    private var pendingNotifResult: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "com.vibenova.app/device_info"
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "getDeviceSpecs" -> {
                    val am = getSystemService(Context.ACTIVITY_SERVICE) as ActivityManager
                    val memInfo = ActivityManager.MemoryInfo()
                    am.getMemoryInfo(memInfo)
                    result.success(
                        mapOf(
                            "totalRamBytes" to memInfo.totalMem,
                            "lowRamDevice" to am.isLowRamDevice,
                            "sdkInt" to Build.VERSION.SDK_INT
                        )
                    )
                }

                "isNotificationGranted" -> {
                    result.success(isPostNotificationsGranted())
                }

                "requestNotifications" -> {
                    if (isPostNotificationsGranted()) {
                        result.success(true)
                    } else if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                        pendingNotifResult = result
                        ActivityCompat.requestPermissions(
                            this,
                            arrayOf(Manifest.permission.POST_NOTIFICATIONS),
                            REQ_POST_NOTIFICATIONS
                        )
                    } else {
                        result.success(true)
                    }
                }

                "isBatteryOptimizationIgnored" -> {
                    val pm = getSystemService(Context.POWER_SERVICE) as PowerManager
                    result.success(pm.isIgnoringBatteryOptimizations(packageName))
                }

                "requestIgnoreBatteryOptimizations" -> {
                    @SuppressLint("BatteryLife")
                    val intent = Intent(Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS).apply {
                        data = Uri.parse("package:$packageName")
                    }
                    try {
                        startActivity(intent)
                        result.success(true)
                    } catch (_: Exception) {
                        result.success(false)
                    }
                }

                "openUrl" -> {
                    val url = call.argument<String>("url")
                    if (url.isNullOrBlank()) {
                        result.success(false)
                    } else {
                        try {
                            val intent = Intent(Intent.ACTION_VIEW, Uri.parse(url)).apply {
                                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            }
                            startActivity(intent)
                            result.success(true)
                        } catch (_: Exception) {
                            result.success(false)
                        }
                    }
                }

                "launchExternalDownloader" -> {
                    val songUrl = call.argument<String>("url") ?: ""
                    val pm = packageManager
                    var targetPkg: String? = null
                    val candidateKeywords = listOf("mp3", "mp4", "downloader", "tharusha")
                    try {
                        val launcherIntent = Intent(Intent.ACTION_MAIN).apply {
                            addCategory(Intent.CATEGORY_LAUNCHER)
                        }
                        val apps = pm.queryIntentActivities(launcherIntent, 0)
                        for (info in apps) {
                            val pkg = info.activityInfo.packageName.lowercase()
                            val label = info.loadLabel(pm).toString().lowercase()
                            if (pkg != packageName.lowercase() &&
                                (candidateKeywords.any { pkg.contains(it) && (pkg.contains("down") || pkg.contains("mp3") || pkg.contains("mp4")) } ||
                                    (label.contains("mp3") && label.contains("down")))
                            ) {
                                targetPkg = info.activityInfo.packageName
                                break
                            }
                        }
                    } catch (_: Exception) {}

                    if (targetPkg != null) {
                        val launch = pm.getLaunchIntentForPackage(targetPkg)?.apply {
                            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            if (songUrl.isNotEmpty()) {
                                putExtra(Intent.EXTRA_TEXT, songUrl)
                            }
                        }
                        if (launch != null) {
                            try {
                                startActivity(launch)
                                result.success(true)
                            } catch (_: Exception) {
                                result.success(false)
                            }
                        } else {
                            result.success(false)
                        }
                    } else {
                        result.success(false)
                    }
                }

                else -> result.notImplemented()
            }
        }
    }

    private fun isPostNotificationsGranted(): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) return true
        return ContextCompat.checkSelfPermission(
            this,
            Manifest.permission.POST_NOTIFICATIONS
        ) == PackageManager.PERMISSION_GRANTED
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == REQ_POST_NOTIFICATIONS) {
            val granted = grantResults.isNotEmpty() &&
                grantResults[0] == PackageManager.PERMISSION_GRANTED
            pendingNotifResult?.success(granted)
            pendingNotifResult = null
        }
    }
}
