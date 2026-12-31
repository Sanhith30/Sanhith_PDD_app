package com.saveetha.oralulcerai

import android.content.ContentValues
import android.os.Build
import android.provider.MediaStore
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import kotlin.concurrent.thread

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "oral_ulcer_ai/reports")
            .setMethodCallHandler { call, result ->
                if (call.method != "download" || Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                val bytes = call.argument<ByteArray>("pdf")
                val caseId = call.argument<Number>("caseId")
                if (bytes == null || bytes.isEmpty() || caseId == null) {
                    result.error("invalid", "Missing report data", null)
                    return@setMethodCallHandler
                }
                val resolver = applicationContext.contentResolver
                thread(name = "case-report-download") {
                    try {
                        val values = ContentValues().apply {
                            put(MediaStore.MediaColumns.DISPLAY_NAME, "Clinical_Report_${caseId.toLong()}.pdf")
                            put(MediaStore.MediaColumns.MIME_TYPE, "application/pdf")
                            put(MediaStore.MediaColumns.IS_PENDING, 1)
                        }
                        val uri = checkNotNull(resolver.insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, values))
                        try {
                            checkNotNull(resolver.openOutputStream(uri)).use { it.write(bytes) }
                            values.clear()
                            values.put(MediaStore.MediaColumns.IS_PENDING, 0)
                            check(resolver.update(uri, values, null, null) == 1)
                        } catch (e: Exception) {
                            resolver.delete(uri, null, null)
                            throw e
                        }
                        result.success(null)
                    } catch (_: Exception) {
                        result.error("download", "Could not save report to Downloads", null)
                    }
                }
            }
    }
}
