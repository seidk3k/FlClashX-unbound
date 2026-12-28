package com.follow.clashx

import android.content.ContentUris
import android.content.ContentValues
import android.os.Build
import android.os.Bundle
import android.os.Environment
import android.os.Handler
import android.os.Looper
import android.provider.MediaStore
import com.follow.clashx.plugins.AppPlugin
import com.follow.clashx.plugins.BatteryPlugin
import com.follow.clashx.plugins.ServicePlugin
import com.follow.clashx.plugins.TilePlugin
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.IOException
import kotlin.concurrent.thread

class MainActivity : FlutterActivity() {
    private val highRefreshRate by lazy { HighRefreshRate(this) }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        Haptics.applyTo(this)
        if (savedInstanceState == null) {
            Haptics.rise(this, LAUNCH_RISE_MS)
        }
    }

    override fun onResume() {
        super.onResume()
        highRefreshRate.pin()
    }

    override fun onPause() {
        highRefreshRate.release()
        super.onPause()
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        flutterEngine.plugins.add(AppPlugin())
        flutterEngine.plugins.add(BatteryPlugin())
        flutterEngine.plugins.add(ServicePlugin())
        flutterEngine.plugins.add(TilePlugin())
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, DOWNLOADS_CHANNEL)
            .setMethodCallHandler { call, result ->
                if (call.method != "saveTextToDownloads") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                val fileName = call.argument<String>("fileName")?.trim().orEmpty()
                val content = call.argument<String>("content") ?: ""
                val mimeType = call.argument<String>("mimeType")?.trim()
                    .takeUnless { it.isNullOrEmpty() } ?: "text/plain"
                if (fileName.isEmpty()) {
                    result.error("INVALID_ARGS", "fileName is empty", null)
                    return@setMethodCallHandler
                }
                val mainHandler = Handler(Looper.getMainLooper())
                thread {
                    try {
                        val savedName = saveTextToDownloads(fileName, content, mimeType)
                        mainHandler.post { result.success(savedName) }
                    } catch (e: Exception) {
                        mainHandler.post {
                            result.error("SAVE_FAILED", e.message ?: e.javaClass.simpleName, null)
                        }
                    }
                }
            }
        ServiceState.attachFlutterEngine(flutterEngine)
        flutterEngine.addEngineLifecycleListener(stopVibrationOnRestart)
    }

    // A hot restart drops the Dart side mid-hold without letting it stop the motor.
    private val stopVibrationOnRestart = object : FlutterEngine.EngineLifecycleListener {
        override fun onPreEngineRestart() = Haptics.stop(this@MainActivity)

        override fun onEngineWillDestroy() = Unit
    }

    private fun saveTextToDownloads(fileName: String, content: String, mimeType: String): String {
        val bytes = content.toByteArray(Charsets.UTF_8)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            val resolver = contentResolver
            val collection = MediaStore.Downloads.EXTERNAL_CONTENT_URI
            val relativePath = "${Environment.DIRECTORY_DOWNLOADS}/"

            // Try to remove our own previous copy so repeated exports overwrite cleanly.
            val projection = arrayOf(MediaStore.Downloads._ID)
            val selection = "${MediaStore.Downloads.DISPLAY_NAME} = ? AND ${MediaStore.Downloads.RELATIVE_PATH} = ?"
            val selectionArgs = arrayOf(fileName, relativePath)
            resolver.query(collection, projection, selection, selectionArgs, null)?.use { cursor ->
                val idColumn = cursor.getColumnIndexOrThrow(MediaStore.Downloads._ID)
                while (cursor.moveToNext()) {
                    val existingUri = ContentUris.withAppendedId(collection, cursor.getLong(idColumn))
                    try {
                        resolver.delete(existingUri, null, null)
                    } catch (_: SecurityException) {
                        // Owned by another app/signature; MediaStore will assign a unique DISPLAY_NAME.
                    }
                }
            }

            val values = ContentValues().apply {
                put(MediaStore.Downloads.DISPLAY_NAME, fileName)
                put(MediaStore.Downloads.MIME_TYPE, mimeType)
                put(MediaStore.Downloads.RELATIVE_PATH, relativePath)
                put(MediaStore.Downloads.IS_PENDING, 1)
            }
            val uri = resolver.insert(collection, values)
                ?: throw IOException("Failed to create MediaStore download entry")
            try {
                resolver.openOutputStream(uri, "w")?.use { output ->
                    output.write(bytes)
                    output.flush()
                } ?: throw IOException("Failed to open output stream for download entry")
                val doneValues = ContentValues().apply {
                    put(MediaStore.Downloads.IS_PENDING, 0)
                }
                resolver.update(uri, doneValues, null, null)
            } catch (e: Exception) {
                try {
                    resolver.delete(uri, null, null)
                } catch (_: Exception) {
                }
                throw e
            }

            resolver.query(
                uri,
                arrayOf(MediaStore.Downloads.DISPLAY_NAME),
                null,
                null,
                null,
            )?.use { cursor ->
                if (cursor.moveToFirst()) {
                    val nameIdx = cursor.getColumnIndex(MediaStore.Downloads.DISPLAY_NAME)
                    if (nameIdx >= 0) {
                        val actual = cursor.getString(nameIdx)
                        if (!actual.isNullOrBlank()) {
                            return actual
                        }
                    }
                }
            }
            return fileName
        }

        @Suppress("DEPRECATION")
        val dir = Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_DOWNLOADS)
        if (!dir.exists() && !dir.mkdirs()) {
            throw IOException("Failed to create Downloads directory")
        }
        val target = File(dir, fileName)
        target.writeBytes(bytes)
        return target.name
    }

    override fun onDestroy() {
        flutterEngine?.removeEngineLifecycleListener(stopVibrationOnRestart)
        flutterEngine?.let(ServiceState::detachFlutterEngine)
        super.onDestroy()
    }
}

private const val LAUNCH_RISE_MS = 600L
private const val DOWNLOADS_CHANNEL = "com.follow.clashx/downloads"
