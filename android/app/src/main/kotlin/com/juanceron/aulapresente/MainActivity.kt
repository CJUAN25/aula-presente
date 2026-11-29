package com.juanceron.aulapresente

import android.content.ActivityNotFoundException
import android.content.Intent
import android.net.Uri
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var proximity: AttendanceProximity? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        proximity = AttendanceProximity(this, flutterEngine.dartExecutor.binaryMessenger)
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "aula_presente/semester_report"
        ).setMethodCallHandler { call, result ->
            if (call.method != "open") {
                result.notImplemented()
                return@setMethodCallHandler
            }
            val uri = call.argument<String>("uri")?.let(Uri::parse)
            if (uri == null || uri.scheme != "content") {
                result.error("invalid_document", "El archivo guardado no está disponible.", null)
                return@setMethodCallHandler
            }
            val intent = Intent(Intent.ACTION_VIEW)
                .setDataAndType(uri, "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet")
                .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            try {
                startActivity(intent)
                result.success(null)
            } catch (_: ActivityNotFoundException) {
                result.error("no_viewer", "Abre el archivo desde tu aplicación de hojas de cálculo.", null)
            } catch (_: SecurityException) {
                result.error("permission", "Abre el archivo desde la carpeta donde lo guardaste.", null)
            }
        }
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        proximity?.onPermissions(requestCode, grantResults)
    }

    override fun onPause() {
        proximity?.stop()
        super.onPause()
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        proximity?.dispose()
        proximity = null
        super.cleanUpFlutterEngine(flutterEngine)
    }
}
