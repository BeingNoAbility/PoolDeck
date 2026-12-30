package io.github.beingnoability.pooldeck

import android.app.Activity
import android.content.Intent
import android.net.Uri
import android.provider.OpenableColumns
import android.view.WindowManager
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.io.File
import java.io.FileOutputStream
import java.util.UUID
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors

class MainActivity : FlutterFragmentActivity() {
    companion object {
        private const val SECURITY_CHANNEL = "io.github.beingnoability.pooldeck/platform_security"
        private const val REQUEST_SAF_EXPORT = 4901
        private const val REQUEST_SAF_PICK = 4902
        private const val REQUEST_SAF_PICK_STREAM = 4903
        private const val DEFAULT_MAX_PICK_BYTES = 50 * 1024 * 1024 // 50 MB
    }

    private val safIoExecutor: ExecutorService = Executors.newSingleThreadExecutor()
    private var pendingSafResult: MethodChannel.Result? = null
    private var pendingSafBytes: ByteArray? = null
    private var pendingPickResult: MethodChannel.Result? = null
    private var pendingPickMaxBytes: Int = DEFAULT_MAX_PICK_BYTES
    private var pendingStreamPickResult: MethodChannel.Result? = null
    private var pendingStreamPickMaxBytes: Int = DEFAULT_MAX_PICK_BYTES

    override fun onDestroy() {
        safIoExecutor.shutdown()
        super.onDestroy()
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            SECURITY_CHANNEL,
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "setFlagSecure" -> {
                    val enabled = call.argument<Boolean>("enabled") ?: false
                    runOnUiThread {
                        if (enabled) {
                            window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
                        } else {
                            window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
                        }
                    }
                    result.success(true)
                }

                "exportBytesWithSaf" -> {
                    if (pendingSafResult != null) {
                        result.error("BUSY", "Another SAF export is already in progress", null)
                        return@setMethodCallHandler
                    }
                    val filename = call.argument<String>("filename") ?: "truenas-config.tar"
                    val mimeType = call.argument<String>("mimeType") ?: "application/octet-stream"
                    val bytes = call.argument<ByteArray>("bytes")
                    if (bytes == null) {
                        result.error("INVALID_ARGS", "Missing bytes payload", null)
                        return@setMethodCallHandler
                    }
                    pendingSafResult = result
                    pendingSafBytes = bytes
                    val intent = Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                        addCategory(Intent.CATEGORY_OPENABLE)
                        type = mimeType
                        putExtra(Intent.EXTRA_TITLE, filename)
                    }
                    try {
                        @Suppress("DEPRECATION")
                        startActivityForResult(intent, REQUEST_SAF_EXPORT)
                    } catch (e: Exception) {
                        pendingSafResult = null
                        pendingSafBytes = null
                        result.error("SAF_UNAVAILABLE", e.message, null)
                    }
                }

                "pickFileBytesWithSaf" -> {
                    if (pendingPickResult != null) {
                        result.error("BUSY", "Another SAF file picker is already open", null)
                        return@setMethodCallHandler
                    }
                    val maxBytes = call.argument<Int>("maxBytes") ?: DEFAULT_MAX_PICK_BYTES
                    val mimeTypes = call.argument<List<String>>("mimeTypes")
                    pendingPickResult = result
                    pendingPickMaxBytes = maxBytes
                    val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                        addCategory(Intent.CATEGORY_OPENABLE)
                        type = if (mimeTypes != null && mimeTypes.size == 1) mimeTypes[0] else "*/*"
                        if (mimeTypes != null && mimeTypes.size > 1) {
                            putExtra(Intent.EXTRA_MIME_TYPES, mimeTypes.toTypedArray())
                        }
                    }
                    try {
                        @Suppress("DEPRECATION")
                        startActivityForResult(intent, REQUEST_SAF_PICK)
                    } catch (e: Exception) {
                        pendingPickResult = null
                        result.error("SAF_UNAVAILABLE", e.message, null)
                    }
                }

                "pickFileToCacheWithSaf" -> {
                    if (pendingStreamPickResult != null) {
                        result.error("BUSY", "Another SAF file picker is already open", null)
                        return@setMethodCallHandler
                    }
                    val maxBytes = call.argument<Int>("maxBytes") ?: DEFAULT_MAX_PICK_BYTES
                    val mimeTypes = call.argument<List<String>>("mimeTypes")
                    pendingStreamPickResult = result
                    pendingStreamPickMaxBytes = maxBytes
                    val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                        addCategory(Intent.CATEGORY_OPENABLE)
                        type = if (mimeTypes != null && mimeTypes.size == 1) mimeTypes[0] else "*/*"
                        if (mimeTypes != null && mimeTypes.size > 1) {
                            putExtra(Intent.EXTRA_MIME_TYPES, mimeTypes.toTypedArray())
                        }
                    }
                    try {
                        @Suppress("DEPRECATION")
                        startActivityForResult(intent, REQUEST_SAF_PICK_STREAM)
                    } catch (e: Exception) {
                        pendingStreamPickResult = null
                        result.error("SAF_UNAVAILABLE", e.message, null)
                    }
                }

                else -> result.notImplemented()
            }
        }
    }

    @Suppress("DEPRECATION")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode == REQUEST_SAF_EXPORT) {
            val callback = pendingSafResult
            val bytes = pendingSafBytes
            pendingSafResult = null
            pendingSafBytes = null
            if (callback == null) {
                super.onActivityResult(requestCode, resultCode, data)
                return
            }
            if (resultCode != Activity.RESULT_OK || data?.data == null || bytes == null) {
                callback.success(null)
                return
            }
            val uri: Uri = data.data!!
            safIoExecutor.execute {
                try {
                    contentResolver.openOutputStream(uri, "wt")?.use { out ->
                        out.write(bytes)
                        out.flush()
                    } ?: throw IllegalStateException("Unable to open SAF output stream")
                    runOnUiThread { callback.success(uri.toString()) }
                } catch (e: Exception) {
                    runOnUiThread { callback.error("SAF_WRITE_FAILED", e.message, null) }
                }
            }
            return
        }

        if (requestCode == REQUEST_SAF_PICK) {
            val callback = pendingPickResult
            val maxBytes = pendingPickMaxBytes
            pendingPickResult = null
            if (callback == null) {
                super.onActivityResult(requestCode, resultCode, data)
                return
            }
            if (resultCode != Activity.RESULT_OK || data?.data == null) {
                callback.success(null)
                return
            }
            val uri: Uri = data.data!!
            safIoExecutor.execute {
                try {
                    var displayName = "upload.bin"
                    contentResolver.query(uri, null, null, null, null)?.use { cursor ->
                        val nameIdx = cursor.getColumnIndex(OpenableColumns.DISPLAY_NAME)
                        if (cursor.moveToFirst() && nameIdx >= 0) {
                            val candidate = cursor.getString(nameIdx)
                            if (!candidate.isNullOrBlank()) {
                                displayName = candidate
                            }
                        }
                    }
                    val out = ByteArrayOutputStream()
                    val buf = ByteArray(65536)
                    var total = 0
                    var tooLarge = false
                    contentResolver.openInputStream(uri)?.use { input ->
                        while (true) {
                            val read = input.read(buf)
                            if (read <= 0) break
                            total += read
                            if (total > maxBytes) {
                                tooLarge = true
                                break
                            }
                            out.write(buf, 0, read)
                        }
                    } ?: throw IllegalStateException("Unable to open SAF input stream")
                    if (tooLarge) {
                        runOnUiThread {
                            callback.error(
                                "FILE_TOO_LARGE",
                                "Selected file exceeds maximum limit of $maxBytes bytes",
                                null,
                            )
                        }
                    } else {
                        val payload = mapOf(
                            "name" to displayName,
                            "bytes" to out.toByteArray(),
                        )
                        runOnUiThread { callback.success(payload) }
                    }
                } catch (e: Exception) {
                    runOnUiThread { callback.error("SAF_READ_FAILED", e.message, null) }
                }
            }
            return
        }

        if (requestCode == REQUEST_SAF_PICK_STREAM) {
            val callback = pendingStreamPickResult
            val maxBytes = pendingStreamPickMaxBytes
            pendingStreamPickResult = null
            if (callback == null) {
                super.onActivityResult(requestCode, resultCode, data)
                return
            }
            if (resultCode != Activity.RESULT_OK || data?.data == null) {
                callback.success(null)
                return
            }
            val uri: Uri = data.data!!
            safIoExecutor.execute {
                val uploadDir = File(cacheDir, "saf_uploads")
                if (!uploadDir.exists()) uploadDir.mkdirs()
                val tempFile = File(uploadDir, "saf_${System.currentTimeMillis()}_${UUID.randomUUID()}.bin")
                try {
                    var displayName = "upload.bin"
                    contentResolver.query(uri, null, null, null, null)?.use { cursor ->
                        val nameIdx = cursor.getColumnIndex(OpenableColumns.DISPLAY_NAME)
                        if (cursor.moveToFirst() && nameIdx >= 0) {
                            val candidate = cursor.getString(nameIdx)
                            if (!candidate.isNullOrBlank()) {
                                displayName = candidate
                            }
                        }
                    }
                    val buf = ByteArray(65536)
                    var total = 0
                    var tooLarge = false
                    contentResolver.openInputStream(uri)?.use { input ->
                        FileOutputStream(tempFile).use { out ->
                            while (true) {
                                val read = input.read(buf)
                                if (read <= 0) break
                                total += read
                                if (total > maxBytes) {
                                    tooLarge = true
                                    break
                                }
                                out.write(buf, 0, read)
                            }
                            out.flush()
                        }
                    } ?: throw IllegalStateException("Unable to open SAF input stream")
                    if (tooLarge) {
                        tempFile.delete()
                        runOnUiThread {
                            callback.error(
                                "FILE_TOO_LARGE",
                                "Selected file exceeds maximum limit of $maxBytes bytes",
                                null,
                            )
                        }
                    } else {
                        val payload = mapOf(
                            "name" to displayName,
                            "path" to tempFile.absolutePath,
                            "size" to total,
                        )
                        runOnUiThread { callback.success(payload) }
                    }
                } catch (e: Exception) {
                    tempFile.delete()
                    runOnUiThread { callback.error("SAF_READ_FAILED", e.message, null) }
                }
            }
            return
        }

        super.onActivityResult(requestCode, resultCode, data)
    }
}
