package com.shashwat.flowstate

import android.accessibilityservice.AccessibilityServiceInfo
import android.app.NotificationChannel
import android.app.NotificationManager
import android.content.Context
import android.content.Intent
import android.provider.Settings
import android.view.accessibility.AccessibilityManager
import android.net.Uri
import android.os.Build
import android.text.TextUtils
import android.content.ComponentName
import android.app.admin.DevicePolicyManager
import androidx.annotation.NonNull
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity: FlutterActivity() {
    private val CHANNEL = "com.shashwat.flowstate/accessibility"

    // Track whether break was active last check — to trigger overlay on transition
    private var wasBreakActive = false
    private var wasBlockingActive = true

    private fun showStatusNotification(title: String, message: String) {
        val notificationManager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        val channelId = "flowstate_status"
        
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel(channelId, "FlowState Status", NotificationManager.IMPORTANCE_DEFAULT)
            notificationManager.createNotificationChannel(channel)
        }

        val notification = androidx.core.app.NotificationCompat.Builder(this, channelId)
            .setContentTitle(title)
            .setContentText(message)
            .setSmallIcon(android.R.drawable.ic_dialog_info)
            .setPriority(androidx.core.app.NotificationCompat.PRIORITY_DEFAULT)
            .setAutoCancel(true)
            .build()

        notificationManager.notify(202, notification)
    }

    private fun checkAccessibilityPermission(): Boolean {
        val am = getSystemService(Context.ACCESSIBILITY_SERVICE) as AccessibilityManager
        val enabledServices = am.getEnabledAccessibilityServiceList(AccessibilityServiceInfo.FEEDBACK_ALL_MASK)
        for (service in enabledServices) {
            if (service.id.contains(packageName) && service.id.contains("NoScrollAccessibilityService")) {
                return true
            }
        }
        return false
    }

    private fun requestBatteryOptimization() {
        val intent = Intent()
        val packageName = packageName
        val pm = getSystemService(Context.POWER_SERVICE) as android.os.PowerManager
        if (!pm.isIgnoringBatteryOptimizations(packageName)) {
            intent.action = Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS
            intent.data = android.net.Uri.parse("package:$packageName")
            startActivity(intent)
        }
    }

    private fun isBatteryOptimizationIgnored(): Boolean {
        val pm = getSystemService(Context.POWER_SERVICE) as android.os.PowerManager
        return pm.isIgnoringBatteryOptimizations(packageName)
    }

    private fun requestDeviceAdmin() {
        val componentName = ComponentName(this, NoScrollDeviceAdminReceiver::class.java)
        val intent = Intent(DevicePolicyManager.ACTION_ADD_DEVICE_ADMIN)
        intent.putExtra(DevicePolicyManager.EXTRA_DEVICE_ADMIN, componentName)
        intent.putExtra(DevicePolicyManager.EXTRA_ADD_EXPLANATION, "Activate device admin to prevent uninstall and ensure focus.")
        startActivity(intent)
    }

    private fun isDeviceAdminActive(): Boolean {
        val dpm = getSystemService(Context.DEVICE_POLICY_SERVICE) as DevicePolicyManager
        val componentName = ComponentName(this, NoScrollDeviceAdminReceiver::class.java)
        return dpm.isAdminActive(componentName)
    }

    private fun hasOverlayPermission(): Boolean {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            Settings.canDrawOverlays(this)
        } else {
            true
        }
    }

    private fun requestOverlayPermission() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M && !Settings.canDrawOverlays(this)) {
            val intent = Intent(Settings.ACTION_MANAGE_OVERLAY_PERMISSION, Uri.parse("package:$packageName"))
            startActivity(intent)
        }
    }

    /**
     * Check if a break just started and launch overlay if needed.
     */
    private fun checkAndLaunchOverlay() {
        val isBreak = Config.isBreakActive()
        val isBlocking = Config.isBlockingActive()

        // Notification for Break Start
        if (isBreak && !wasBreakActive) {
            showStatusNotification("Break Time", "Relax, you earned it!")
            if (hasOverlayPermission()) {
                val timeRemaining = Config.timeRemainingInPhase()
                val intent = Intent(this, BreakOverlayService::class.java)
                intent.putExtra(BreakOverlayService.EXTRA_DURATION_MS, timeRemaining)
                intent.putExtra(BreakOverlayService.EXTRA_IS_SECRET, Config.isSecretBreak)
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    startForegroundService(intent)
                } else {
                    startService(intent)
                }
            }
        }
        
        // Notification for Work Start
        if (isBlocking && !wasBlockingActive) {
            showStatusNotification("Focus Time", "Get into the zone!")
        }

        wasBreakActive = isBreak
        wasBlockingActive = isBlocking
    }

    override fun configureFlutterEngine(@NonNull flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "checkPermission" -> result.success(checkAccessibilityPermission())
                "requestPermission" -> {
                    startActivity(Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS))
                    result.success(true)
                }
                "requestBattery" -> {
                    requestBatteryOptimization()
                    result.success(true)
                }
                "isBatteryIgnored" -> result.success(isBatteryOptimizationIgnored())
                "requestAdmin" -> {
                    requestDeviceAdmin()
                    result.success(true)
                }
                "isAdminActive" -> result.success(isDeviceAdminActive())
                "hasOverlayPermission" -> result.success(hasOverlayPermission())
                "requestOverlayPermission" -> {
                    requestOverlayPermission()
                    result.success(true)
                }
                "updateConfig" -> {
                    val args = call.arguments as Map<String, Boolean>
                    Config.blockShorts = args["blockShorts"] ?: true
                    Config.blockReels = args["blockReels"] ?: true
                    Config.blockTikTok = args["blockTikTok"] ?: true
                    Config.blockSnapchat = args["blockSnapchat"] ?: true
                    Config.blockFacebook = args["blockFacebook"] ?: true
                    result.success(true)
                }
                "setMode" -> {
                    val mode = call.arguments as Int
                    Config.currentMode = mode
                    if (mode == Config.MODE_PULSE) {
                        Config.startPulseCycle()
                    }
                    result.success(true)
                }
                "setCustomConfig" -> {
                    val isActive = call.argument<Boolean>("isActive") ?: false
                    val durationMs = (call.argument<Number>("durationMs"))?.toLong() ?: 0L
                    
                    Config.isCustomBlockingActive = isActive
                    if (durationMs > 0) {
                        Config.customEndTime = System.currentTimeMillis() + durationMs
                    } else {
                        Config.customEndTime = 0L
                    }
                    result.success(true)
                }
                "getCustomStatus" -> {
                    val remaining = if (Config.customEndTime > 0) Config.customEndTime - System.currentTimeMillis() else 0L
                    result.success(mapOf(
                        "isActive" to Config.isCustomBlockingActive,
                        "remainingMs" to remaining.coerceAtLeast(0)
                    ))
                }
                "getBreakStatus" -> {
                    checkAndLaunchOverlay()
                    result.success(Config.getBreakStatus())
                }
                "forceBreak" -> {
                    val isSecret = call.argument<Boolean>("isSecret") ?: false
                    Config.isSecretBreak = isSecret
                    Config.forceBreak()
                    checkAndLaunchOverlay()
                    result.success(true)
                }
                "getBlockedApps" -> result.success(Config.blockedApps.toList())
                "setBlockedApps" -> {
                    val apps = call.argument<List<String>>("apps") ?: emptyList()
                    Config.blockedApps.clear()
                    Config.blockedApps.addAll(apps)
                    Config.save(this) // Persist
                    result.success(true)
                }
                "updateDurations" -> {
                    val workMs = (call.argument<Number>("workDurationMs"))?.toLong()
                    val breakMs = (call.argument<Number>("breakDurationMs"))?.toLong()
                    if (workMs != null && breakMs != null) {
                        Config.workDurationMs = workMs
                        Config.breakDurationMs = breakMs
                        result.success(true)
                    } else {
                        result.error("INVALID_ARGS", "Missing duration arguments", null)
                    }
                }
                "updateTheme" -> {
                    val args = call.arguments as Map<String, Number>
                    Config.themeSurfaceContainer = args["surfaceContainer"]?.toInt() ?: 0
                    Config.themeOnSurface = args["onSurface"]?.toInt() ?: 0
                    Config.themePrimary = args["primary"]?.toInt() ?: 0
                    Config.themeOnPrimary = args["onPrimary"]?.toInt() ?: 0
                    Config.themeOutline = args["outline"]?.toInt() ?: 0
                    result.success(true)
                }
                "getInstalledApps" -> getInstalledApps(result)
                else -> result.notImplemented()
            }
        }
    }

    private fun getInstalledApps(result: MethodChannel.Result) {
        Thread {
            Config.load(this) // Ensure Config is loaded just in case (though Flutter handles init)
            val pm = packageManager
            val packages = pm.getInstalledPackages(0)
            val list = mutableListOf<Map<String, Any>>()
            
            for (info in packages) {
                try {
                    // Only apps with launch intent
                    if (pm.getLaunchIntentForPackage(info.packageName) != null) {
                        val appInfo = info.applicationInfo
                        if (appInfo != null) {
                            val appName = appInfo.loadLabel(pm).toString()
                            val iconDrawable = appInfo.loadIcon(pm)
                            // RESIZE AND COMPRESS
                            val iconBytes = drawableToBytes(iconDrawable)
                            
                            list.add(mapOf(
                                "packageName" to info.packageName, 
                                "appName" to appName,
                                "icon" to iconBytes
                            ))
                        }
                    }
                } catch (e: Exception) {
                    // ignore
                }
            }
            
            runOnUiThread {
                result.success(list)
            }
        }.start()
    }

    private fun drawableToBytes(drawable: android.graphics.drawable.Drawable): ByteArray {
        val bitmap = if (drawable is android.graphics.drawable.BitmapDrawable) {
            drawable.bitmap
        } else {
            val bitmap = android.graphics.Bitmap.createBitmap(
                drawable.intrinsicWidth.coerceAtLeast(1), 
                drawable.intrinsicHeight.coerceAtLeast(1), 
                android.graphics.Bitmap.Config.ARGB_8888
            )
            val canvas = android.graphics.Canvas(bitmap)
            drawable.setBounds(0, 0, canvas.width, canvas.height)
            drawable.draw(canvas)
            bitmap
        }
        
        // Resize to thumbnail (64x64)
        val scaledBitmap = android.graphics.Bitmap.createScaledBitmap(bitmap, 64, 64, true)

        val stream = java.io.ByteArrayOutputStream()
        // Use JPEG for speed/size or PNG. WEBP is best but requires API check? 
        // Build.VERSION.SDK_INT >= Build.VERSION_CODES.R (30) for WEBP_LOSSY
        // Standard WEBP was added in API 14.
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
             scaledBitmap.compress(android.graphics.Bitmap.CompressFormat.WEBP_LOSSY, 75, stream)
        } else {
             scaledBitmap.compress(android.graphics.Bitmap.CompressFormat.WEBP, 75, stream)
        }
        return stream.toByteArray()
    }

}
