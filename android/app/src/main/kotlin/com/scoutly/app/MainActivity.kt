package com.scoutly.app

import android.content.ContentValues
import android.os.Build
import android.provider.MediaStore
import androidx.annotation.RequiresApi
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.IOException
import kotlin.concurrent.thread

// libyan_payments_for_mypay needs a FragmentActivity.
class MainActivity : FlutterFragmentActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // lib/core/utils/pdf_saving.dart asks.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "scoutly/downloads")
            .setMethodCallHandler { call, result ->
                val name = call.argument<String>("name")
                val bytes = call.argument<ByteArray>("bytes")
                when {
                    call.method != "savePdf" -> result.notImplemented()
                    name == null || bytes == null -> result.error("arguments", null, null)
                    // Before Android 10 this needs a permission.
                    Build.VERSION.SDK_INT < Build.VERSION_CODES.Q -> result.success(false)
                    else -> thread {
                        val problem = runCatching { putInDownloads(name, bytes) }.exceptionOrNull()
                        runOnUiThread {
                            if (problem == null) result.success(true)
                            else result.error("downloads", problem.message, null)
                        }
                    }
                }
            }
    }

    @RequiresApi(Build.VERSION_CODES.Q)
    private fun putInDownloads(name: String, bytes: ByteArray) {
        val file = ContentValues().apply {
            put(MediaStore.Downloads.DISPLAY_NAME, name)
            put(MediaStore.Downloads.MIME_TYPE, "application/pdf")
            // Other apps see the file once it is complete.
            put(MediaStore.Downloads.IS_PENDING, 1)
        }
        val uri = contentResolver.insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, file)
            ?: throw IOException("No Downloads folder")
        try {
            val stream = contentResolver.openOutputStream(uri)
                ?: throw IOException("The file cannot be written")
            stream.use { it.write(bytes) }
            val complete = ContentValues().apply { put(MediaStore.Downloads.IS_PENDING, 0) }
            contentResolver.update(uri, complete, null, null)
        } catch (problem: Exception) {
            contentResolver.delete(uri, null, null)
            throw problem
        }
    }
}
