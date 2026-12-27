package com.follow.clash.plugins

import android.app.Activity
import android.app.ActivityManager
import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.os.Build
import android.provider.Settings
import androidx.core.net.toUri
import com.follow.clash.common.Components
import com.follow.clash.common.GlobalState
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.embedding.engine.plugins.activity.ActivityAware
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

// NekoVPN, for lib/neko/phone_close.dart: every call answers.
class NekoPhoneClosePlugin : FlutterPlugin, MethodChannel.MethodCallHandler, ActivityAware {
    private lateinit var context: Context
    private lateinit var channel: MethodChannel
    private var activity: Activity? = null

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        context = binding.applicationContext
        channel = MethodChannel(
            binding.binaryMessenger,
            "${Components.PACKAGE_NAME}/neko_phone_close",
        )
        channel.setMethodCallHandler(this)
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        channel.setMethodCallHandler(null)
    }

    override fun onAttachedToActivity(binding: ActivityPluginBinding) {
        activity = binding.activity
    }

    override fun onDetachedFromActivityForConfigChanges() {
        activity = null
    }

    override fun onReattachedToActivityForConfigChanges(binding: ActivityPluginBinding) {
        activity = binding.activity
    }

    override fun onDetachedFromActivity() {
        activity = null
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "exits" -> GlobalState.launch {
                val exits = exits()
                withContext(Dispatchers.Main) { result.success(exits) }
            }
            "openAutostart" -> {
                openPage(AUTOSTART_ACTION)
                result.success(null)
            }
            "openLock" -> {
                openPage(SECURITY_SETTINGS_ACTION, SECURITY_ACTION)
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    private fun exits(): List<Map<String, Any?>> {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.R) return emptyList()
        val manager = context.getSystemService(ActivityManager::class.java) ?: return emptyList()
        return runCatching {
            manager.getHistoricalProcessExitReasons(context.packageName, ANY_PID, EVERY_RECORD)
        }.getOrDefault(emptyList()).map {
            mapOf(
                "timestamp" to it.timestamp,
                "importance" to it.importance,
                "description" to it.description,
            )
        }
    }

    // The first page of the Security app that opens, or else the app's own page.
    private fun openPage(vararg actions: String) {
        val pages = actions.map { Intent(it).setPackage(SECURITY_PACKAGE) } + Intent(
            Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
            "package:${context.packageName}".toUri(),
        )
        pages.any(::opens)
    }

    private fun opens(page: Intent): Boolean {
        val activity = activity ?: return false
        return try {
            activity.startActivity(page)
            true
        } catch (_: ActivityNotFoundException) {
            false
        } catch (_: SecurityException) {
            false
        }
    }

    private companion object {
        const val ANY_PID = 0
        const val EVERY_RECORD = 0
        const val AUTOSTART_ACTION = "miui.intent.action.OP_AUTO_START"

        // "Lock apps" itself is closed to other apps; it is two taps from these settings.
        const val SECURITY_SETTINGS_ACTION =
            "com.miui.securitycenter.action.SECURITYCENTER_SETTINGS"
        const val SECURITY_ACTION = "miui.intent.action.SECURITY_CENTER"
        const val SECURITY_PACKAGE = "com.miui.securitycenter"
    }
}
