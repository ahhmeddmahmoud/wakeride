package com.wakeride.wakeride

import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.PowerManager
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val batteryRequestCode = 4201
    private var pendingBatteryResult: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "wakeride/battery")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "isUnrestricted" -> result.success(isUnrestricted())
                    "requestUnrestricted" -> requestUnrestricted(result)
                    else -> result.notImplemented()
                }
            }
    }

    private fun isUnrestricted(): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M) return true
        val power = getSystemService(Context.POWER_SERVICE) as PowerManager
        return power.isIgnoringBatteryOptimizations(packageName)
    }

    private fun requestUnrestricted(result: MethodChannel.Result) {
        if (isUnrestricted() || pendingBatteryResult != null) {
            result.success(null)
            return
        }
        try {
            val intent = Intent(Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS)
                .setData(Uri.parse("package:$packageName"))
            pendingBatteryResult = result
            startActivityForResult(intent, batteryRequestCode)
        } catch (error: Exception) {
            pendingBatteryResult = null
            result.success(null)
        }
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == batteryRequestCode) {
            pendingBatteryResult?.success(null)
            pendingBatteryResult = null
        }
    }
}
