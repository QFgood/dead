package com.dockdesk.dockdesk

import android.content.Intent
import android.net.ConnectivityManager
import android.net.NetworkCapabilities
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.net.Inet4Address

class MainActivity : FlutterActivity() {
    @Suppress("DEPRECATION")
    override fun onResume() {
        super.onResume()
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M) return
        try {
            val screen = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                display ?: return
            } else {
                windowManager.defaultDisplay
            }
            val current = screen.mode
            val fastest = screen.supportedModes
                .filter { it.physicalWidth == current.physicalWidth &&
                    it.physicalHeight == current.physicalHeight }
                .maxByOrNull { it.refreshRate } ?: return
            val params = window.attributes
            if (params.preferredDisplayModeId != fastest.modeId ||
                params.preferredRefreshRate != fastest.refreshRate) {
                params.preferredRefreshRate = fastest.refreshRate
                params.preferredDisplayModeId = fastest.modeId
                window.attributes = params
            }
        } catch (_: RuntimeException) {
            // Display mode selection is optional on vendor window managers.
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "dockdesk/lan")
            .setMethodCallHandler { call, result ->
                if (call.method == "wifiIPv4") {
                    try {
                        val manager = requireNotNull(getSystemService(ConnectivityManager::class.java))
                        val networks = listOfNotNull(manager.activeNetwork) + manager.allNetworks
                        val address = networks.asSequence().filter {
                            manager.getNetworkCapabilities(it)?.hasTransport(
                                NetworkCapabilities.TRANSPORT_WIFI
                            ) == true
                        }.mapNotNull { network ->
                            manager.getLinkProperties(network)?.linkAddresses
                                ?.map { it.address }
                                ?.filterIsInstance<Inet4Address>()
                                ?.firstOrNull()?.hostAddress
                        }.firstOrNull()
                        result.success(address)
                    } catch (error: Exception) {
                        result.error("wifi_unavailable", error.message, null)
                    }
                } else {
                    result.notImplemented()
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "dockdesk/app_update")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "supportsArm64" -> result.success(Build.SUPPORTED_ABIS.contains("arm64-v8a"))
                    "installApk" -> {
                        try {
                            result.success(installApk(call.arguments as? String))
                        } catch (error: IllegalArgumentException) {
                            result.error("invalid_apk", error.message, null)
                        } catch (error: Exception) {
                            result.error("installer_unavailable", "无法打开 Android 系统安装器", null)
                        }
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun installApk(path: String?): Boolean {
        val updateDirectory = File(cacheDir, "dockdesk-updates").canonicalFile
        val apk = File(requireNotNull(path)).canonicalFile
        require(apk.path.startsWith(updateDirectory.path + File.separator) &&
            apk.isFile && apk.extension == "apk") { "更新文件无效" }
        @Suppress("DEPRECATION")
        val archive = packageManager.getPackageArchiveInfo(apk.path, 0)
        require(archive?.packageName == packageName) { "下载的 APK 不是 DockDesk" }

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
            !packageManager.canRequestPackageInstalls()
        ) {
            startActivity(Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES, Uri.parse("package:$packageName")))
            return false
        }

        val uri = FileProvider.getUriForFile(this, "$packageName.updates", apk)
        startActivity(Intent(Intent.ACTION_VIEW).apply {
            setDataAndType(uri, "application/vnd.android.package-archive")
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        })
        return true
    }
}
