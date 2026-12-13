package com.todays.app

import android.app.Activity
import android.app.AlarmManager
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.PowerManager
import android.provider.Settings
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

// 必须继承 FlutterFragmentActivity（不能是普通 FlutterActivity）：
// local_auth 的指纹验证在安卓上靠 FragmentActivity 弹 BiometricPrompt，
// 普通 FlutterActivity 会让 authenticate 直接返回
// ERROR_NOT_FRAGMENT_ACTIVITY，系统指纹弹窗根本调不起来
// （2026-12-11“指纹识别没反应”的根因）。
class MainActivity: FlutterFragmentActivity() {
    // 日志导出（SAF ACTION_CREATE_DOCUMENT）的待回结果：
    // Dart 侧调用后先把内容暂存，等用户在系统文件管理器里
    // 选好保存位置（或取消）再把结果回给 Dart。
    private var pendingLogExportResult: MethodChannel.Result? = null
    private var pendingLogExportContent: String? = null
    private var deepLinkChannel: MethodChannel? = null
    private var initialDeepLink: String? = null

    override fun onCreate(savedInstanceState: android.os.Bundle?) {
        super.onCreate(savedInstanceState)
        initialDeepLink = intent?.dataString
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        intent.dataString?.let { link ->
            deepLinkChannel?.invokeMethod("onLink", link)
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // 打开系统“应用详情”页（Todays 的权限 / 通知 / 电池设置入口），
        // 供提醒权限被拒等需要用户手动去设置里开权限时用。
        // 不引入第三方包；iOS 上没有对应原生实现，Dart 侧会吞掉
        // MissingPluginException 并返回 false。
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "todays/app_settings")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "openAppSettings" -> result.success(openAppSettings())
                    "getReminderPermissionStatus" -> result.success(
                        mapOf(
                            "exactAlarmsGranted" to canScheduleExactAlarms(),
                            "batteryOptimizationIgnored" to
                                isIgnoringBatteryOptimizations(),
                        ),
                    )
                    "openExactAlarmSettings" ->
                        result.success(openExactAlarmSettings())
                    "openBatteryOptimizationSettings" ->
                        result.success(openBatteryOptimizationSettings())
                    else -> result.notImplemented()
                }
            }

        // 深链激活：冷启动链接暂存供 Dart 取，热启动直接回调。
        deepLinkChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger, "todays/deep_link")
        deepLinkChannel?.setMethodCallHandler { call, result ->
            if (call.method == "getInitialLink") {
                result.success(initialDeepLink)
                initialDeepLink = null
            } else {
                result.notImplemented()
            }
        }

        // 日志导出：调用系统文件管理器（SAF），让用户自己选保存位置，
        // 再把 Dart 传来的日志文本写到选中的文件里。
        // 结果回传 "saved" / "cancelled" / "failed"，Dart 侧据此提示。
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "todays/log_export")
            .setMethodCallHandler { call, result ->
                if (call.method != "createDocument") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                if (pendingLogExportResult != null) {
                    // 已有一次导出在等用户选位置，不要叠加第二次。
                    result.success("failed")
                    return@setMethodCallHandler
                }
                val fileName = call.argument<String>("fileName") ?: "todays_logs.txt"
                val content = call.argument<String>("content") ?: ""
                try {
                    val intent = Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                        addCategory(Intent.CATEGORY_OPENABLE)
                        type = "text/plain"
                        putExtra(Intent.EXTRA_TITLE, fileName)
                    }
                    pendingLogExportResult = result
                    pendingLogExportContent = content
                    startActivityForResult(intent, LOG_EXPORT_REQUEST_CODE)
                } catch (e: Exception) {
                    pendingLogExportResult = null
                    pendingLogExportContent = null
                    result.success("failed")
                }
            }
    }

    private fun canScheduleExactAlarms(): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) return true
        val alarmManager = getSystemService(Context.ALARM_SERVICE) as? AlarmManager
        return alarmManager?.canScheduleExactAlarms() ?: false
    }

    private fun isIgnoringBatteryOptimizations(): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M) return true
        val powerManager = getSystemService(Context.POWER_SERVICE) as? PowerManager
        return powerManager?.isIgnoringBatteryOptimizations(packageName) ?: false
    }

    private fun openAppSettings(): Boolean {
        return try {
            val intent = Intent(
                Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                Uri.parse("package:$packageName"),
            ).apply { addFlags(Intent.FLAG_ACTIVITY_NEW_TASK) }
            startActivity(intent)
            true
        } catch (e: Exception) {
            false
        }
    }

    private fun openExactAlarmSettings(): Boolean {
        if (canScheduleExactAlarms()) return true
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            try {
                val intent = Intent(
                    Settings.ACTION_REQUEST_SCHEDULE_EXACT_ALARM,
                    Uri.parse("package:$packageName"),
                )
                startActivity(intent)
                return true
            } catch (e: Exception) {
                // 个别厂商系统没有标准入口时，退到应用详情页让用户手动找。
            }
        }
        return openAppSettings()
    }

    private fun openBatteryOptimizationSettings(): Boolean {
        if (isIgnoringBatteryOptimizations()) return true
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            try {
                val intent = Intent(
                    Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS,
                    Uri.parse("package:$packageName"),
                )
                startActivity(intent)
                return true
            } catch (e: Exception) {
                // 请求页不可用时打开电池优化列表，用户仍可手动选择 Todays。
                try {
                    startActivity(Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS))
                    return true
                } catch (ignored: Exception) {
                    // 继续退到应用详情页。
                }
            }
        }
        return openAppSettings()
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != LOG_EXPORT_REQUEST_CODE) return
        val result = pendingLogExportResult ?: return
        val content = pendingLogExportContent ?: ""
        pendingLogExportResult = null
        pendingLogExportContent = null

        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null) {
            result.success("cancelled")
            return
        }
        try {
            val output = contentResolver.openOutputStream(uri, "wt")
                ?: throw IllegalStateException("openOutputStream returned null")
            output.use { stream ->
                stream.write(content.toByteArray(Charsets.UTF_8))
                stream.flush()
            }
            result.success("saved")
        } catch (e: Exception) {
            result.success("failed")
        }
    }

    companion object {
        private const val LOG_EXPORT_REQUEST_CODE = 0x70DA
    }
}
