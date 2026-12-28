package `in`.notesmates.assignmates

import android.os.Build
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // Read by lib/src/services/device_service.dart for writer applications.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "assignmates/device")
            .setMethodCallHandler { call, result ->
                if (call.method == "info") result.success(deviceInfo()) else result.notImplemented()
            }
    }

    private fun deviceInfo(): Map<String, Any> {
        val emulatorSigns = listOf("generic", "emulator", "sdk_gphone", "genymotion", "vbox")
        val build = "${Build.FINGERPRINT} ${Build.MODEL} ${Build.MANUFACTURER} ${Build.PRODUCT}".lowercase()
        return mapOf(
            "id" to (Settings.Secure.getString(contentResolver, Settings.Secure.ANDROID_ID) ?: ""),
            "model" to "${Build.MANUFACTURER} ${Build.MODEL}",
            "os" to "Android ${Build.VERSION.RELEASE}",
            "appVersion" to (packageManager.getPackageInfo(packageName, 0).versionName ?: ""),
            "isEmulator" to emulatorSigns.any { build.contains(it) },
        )
    }
}
