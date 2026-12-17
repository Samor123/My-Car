package com.samer.mycar

import android.app.Activity
import android.content.Intent
import android.net.Uri
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val channelName = "mycar/storage"

    private val createRequestCode = 1001
    private val openRequestCode = 1002

    private var pendingExportResult: MethodChannel.Result? = null
    private var pendingExportJson: String? = null
    private var pendingImportResult: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "appDir" -> result.success(applicationContext.filesDir.absolutePath)
                    "exportData" -> {
                        val json = call.argument<String>("json")
                        val name = call.argument<String>("name") ?: "backup.json"
                        pendingExportResult = result
                        pendingExportJson = json
                        val intent = Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                            addCategory(Intent.CATEGORY_OPENABLE)
                            type = "application/json"
                            putExtra(Intent.EXTRA_TITLE, name)
                        }
                        startActivityForResult(intent, createRequestCode)
                    }
                    "importData" -> {
                        pendingImportResult = result
                        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                            addCategory(Intent.CATEGORY_OPENABLE)
                            type = "*/*"
                            putExtra(Intent.EXTRA_MIME_TYPES, arrayOf("application/json", "text/plain"))
                        }
                        startActivityForResult(intent, openRequestCode)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == createRequestCode) {
            val result = pendingExportResult
            val json = pendingExportJson
            pendingExportResult = null
            pendingExportJson = null
            if (result == null) return
            if (resultCode != Activity.RESULT_OK || data?.data == null) {
                result.success(false)
                return
            }
            val uri: Uri = data.data!!
            try {
                contentResolver.openOutputStream(uri)?.use { out ->
                    out.write((json ?: "").toByteArray(Charsets.UTF_8))
                    out.flush()
                }
                result.success(true)
            } catch (e: Exception) {
                result.error("IO_ERROR", e.message, null)
            }
        } else if (requestCode == openRequestCode) {
            val result = pendingImportResult
            pendingImportResult = null
            if (result == null) return
            if (resultCode != Activity.RESULT_OK || data?.data == null) {
                result.success(null)
                return
            }
            val uri: Uri = data.data!!
            try {
                val text = contentResolver.openInputStream(uri)?.bufferedReader(Charsets.UTF_8)?.readText()
                result.success(text)
            } catch (e: Exception) {
                result.error("IO_ERROR", e.message, null)
            }
        }
    }
}
