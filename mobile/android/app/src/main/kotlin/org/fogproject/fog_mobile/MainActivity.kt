package org.fogproject.fog_mobile

import android.content.ContentValues
import android.os.Build
import android.os.Environment
import android.os.Handler
import android.os.Looper
import android.provider.MediaStore
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.IOException

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // screens that show a key (QR code, password): no screenshot, no
        // screen recording, hidden in the recent apps view
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "fog/secure")
            .setMethodCallHandler { call, result ->
                if (call.method != "setSecure") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                if (call.argument<Boolean>("on") == true) {
                    window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
                } else {
                    window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
                }
                result.success(null)
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "fog/storage")
            .setMethodCallHandler { call, result ->
                if (call.method != "saveToDownloads") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) {
                    result.error("unsupported", "MediaStore downloads need Android 10", null)
                    return@setMethodCallHandler
                }
                val folder = call.argument<String>("folder")!!
                val files = call.argument<List<Map<String, Any>>>("files")!!
                val main = Handler(Looper.getMainLooper())
                // write on a background thread (large images), answer on the main thread
                Thread {
                    try {
                        saveToDownloads(folder, files)
                        main.post { result.success("${Environment.DIRECTORY_DOWNLOADS}/$folder") }
                    } catch (e: Exception) {
                        main.post { result.error("io", e.message, null) }
                    }
                }.start()
            }
    }

    /** Writes the files byte for byte into Download/<folder>/ (Android 10+, no permission). */
    private fun saveToDownloads(folder: String, files: List<Map<String, Any>>) {
        val resolver = contentResolver
        for (f in files) {
            val values = ContentValues().apply {
                put(MediaStore.MediaColumns.DISPLAY_NAME, f["name"] as String)
                put(MediaStore.MediaColumns.MIME_TYPE, f["mime"] as String)
                put(MediaStore.MediaColumns.RELATIVE_PATH, "${Environment.DIRECTORY_DOWNLOADS}/$folder")
                put(MediaStore.MediaColumns.IS_PENDING, 1)
            }
            val uri = resolver.insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, values)
                ?: throw IOException("cannot create ${f["name"]}")
            try {
                resolver.openOutputStream(uri)?.use { it.write(f["bytes"] as ByteArray) }
                    ?: throw IOException("cannot write ${f["name"]}")
                values.clear()
                values.put(MediaStore.MediaColumns.IS_PENDING, 0)
                resolver.update(uri, values, null, null)
            } catch (e: Exception) {
                resolver.delete(uri, null, null) // no half-written file left behind
                throw e
            }
        }
    }
}
