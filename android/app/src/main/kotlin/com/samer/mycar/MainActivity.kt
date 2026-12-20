package com.samer.mycar

import android.app.Activity
import android.content.Intent
import android.os.Handler
import android.os.Looper
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.io.IOException
import java.io.InputStream
import java.nio.ByteBuffer
import java.nio.charset.CharacterCodingException
import java.nio.charset.CodingErrorAction
import java.nio.charset.StandardCharsets
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    private val channelName = "mycar/storage"

    private val createRequestCode = 1001
    private val openRequestCode = 1002
    private val maxBackupBytes = 1024 * 1024

    private val mainHandler = Handler(Looper.getMainLooper())
    private val ioExecutor: ExecutorService = Executors.newSingleThreadExecutor()

    private var pendingExportResult: MethodChannel.Result? = null
    private var pendingExportJson: String? = null
    private var pendingImportResult: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "appDir" -> result.success(applicationContext.filesDir.absolutePath)
                    "exportData" -> startExport(call, result)
                    "importData" -> startImport(result)
                    else -> result.notImplemented()
                }
            }
    }

    private fun startExport(call: MethodCall, result: MethodChannel.Result) {
        if (pendingExportResult != null || pendingImportResult != null) {
            result.error("BUSY", "Another backup operation is already in progress.", null)
            return
        }
        val json = call.argument<String>("json")
        if (json == null) {
            result.error("INVALID_ARGUMENT", "Backup content is missing.", null)
            return
        }
        val name = call.argument<String>("name") ?: "backup.json"
        pendingExportResult = result
        pendingExportJson = json
        val intent = Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
            addCategory(Intent.CATEGORY_OPENABLE)
            type = "application/json"
            putExtra(Intent.EXTRA_TITLE, name)
        }
        try {
            startActivityForResult(intent, createRequestCode)
        } catch (e: Exception) {
            pendingExportResult = null
            pendingExportJson = null
            result.error("IO_ERROR", "Could not open the file picker.", null)
        }
    }

    private fun startImport(result: MethodChannel.Result) {
        if (pendingExportResult != null || pendingImportResult != null) {
            result.error("BUSY", "Another backup operation is already in progress.", null)
            return
        }
        pendingImportResult = result
        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
            addCategory(Intent.CATEGORY_OPENABLE)
            type = "*/*"
            putExtra(Intent.EXTRA_MIME_TYPES, arrayOf("application/json", "text/plain"))
        }
        try {
            startActivityForResult(intent, openRequestCode)
        } catch (e: Exception) {
            pendingImportResult = null
            result.error("IO_ERROR", "Could not open the file picker.", null)
        }
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        when (requestCode) {
            createRequestCode -> onExportPicked(resultCode, data)
            openRequestCode -> onImportPicked(resultCode, data)
        }
    }

    private fun onExportPicked(resultCode: Int, data: Intent?) {
        val result = pendingExportResult ?: return
        val json = pendingExportJson
        pendingExportResult = null
        pendingExportJson = null
        if (resultCode != Activity.RESULT_OK) {
            result.success(false)
            return
        }
        val uri = data?.data
        if (uri == null) {
            result.error("IO_ERROR", "Could not open the backup file for writing.", null)
            return
        }
        val bytes = (json ?: "").toByteArray(Charsets.UTF_8)
        if (bytes.size > maxBackupBytes) {
            result.error("FILE_TOO_LARGE", "The backup is larger than the 1 MiB limit.", null)
            return
        }
        try {
            ioExecutor.execute {
                var failureCode: String? = null
                var failureMessage: String? = null
                try {
                    val stream = contentResolver.openOutputStream(uri, "wt")
                        ?: throw IOException("Output stream unavailable")
                    stream.use { out ->
                        out.write(bytes)
                        out.flush()
                    }
                } catch (e: Exception) {
                    failureCode = "IO_ERROR"
                    failureMessage = "Could not write the backup file."
                }
                mainHandler.post {
                    if (isDestroyed) return@post
                    if (failureCode == null) {
                        result.success(true)
                    } else {
                        result.error(failureCode, failureMessage, null)
                    }
                }
            }
        } catch (e: Exception) {
            result.error("IO_ERROR", "Could not write the backup file.", null)
        }
    }

    private fun onImportPicked(resultCode: Int, data: Intent?) {
        val result = pendingImportResult ?: return
        pendingImportResult = null
        if (resultCode != Activity.RESULT_OK) {
            result.success(null)
            return
        }
        val uri = data?.data
        if (uri == null) {
            result.error("IO_ERROR", "Could not open the backup file for reading.", null)
            return
        }
        try {
            ioExecutor.execute {
                var content: String? = null
                var failureCode: String? = null
                var failureMessage: String? = null
                try {
                    val stream = contentResolver.openInputStream(uri)
                        ?: throw IOException("Input stream unavailable")
                    val bytes = stream.use { readUpTo(it, maxBackupBytes) }
                    val decoder = StandardCharsets.UTF_8.newDecoder()
                        .onMalformedInput(CodingErrorAction.REPORT)
                        .onUnmappableCharacter(CodingErrorAction.REPORT)
                    content = decoder.decode(ByteBuffer.wrap(bytes)).toString()
                } catch (e: FileTooLargeException) {
                    failureCode = "FILE_TOO_LARGE"
                    failureMessage = "The backup file is larger than the 1 MiB limit."
                } catch (e: CharacterCodingException) {
                    failureCode = "INVALID_UTF8"
                    failureMessage = "The backup file is not valid UTF-8."
                } catch (e: Exception) {
                    failureCode = "IO_ERROR"
                    failureMessage = "Could not read the backup file."
                }
                mainHandler.post {
                    if (isDestroyed) return@post
                    if (failureCode == null) {
                        result.success(content)
                    } else {
                        result.error(failureCode, failureMessage, null)
                    }
                }
            }
        } catch (e: Exception) {
            result.error("IO_ERROR", "Could not read the backup file.", null)
        }
    }

    private class FileTooLargeException : IOException()

    private fun readUpTo(input: InputStream, limit: Int): ByteArray {
        val output = ByteArrayOutputStream()
        val buffer = ByteArray(8 * 1024)
        var total = 0
        while (true) {
            val read = input.read(buffer)
            if (read == -1) break
            total += read
            if (total > limit) throw FileTooLargeException()
            output.write(buffer, 0, read)
        }
        return output.toByteArray()
    }

    override fun onDestroy() {
        ioExecutor.shutdown()
        super.onDestroy()
    }
}
