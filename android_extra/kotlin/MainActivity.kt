package __PKG__

import android.content.Intent
import com.google.ar.core.ArCoreApk
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * Tela principal do Flutter + canal "metro_a_metro/ar" para medir com a
 * câmera em realidade aumentada (ARCore, opcional: o app instala em
 * qualquer celular, e a RA só abre nos compatíveis).
 */
class MainActivity : FlutterActivity() {
    private var pending: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "metro_a_metro/ar")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "check" -> {
                        try {
                            val a = ArCoreApk.getInstance().checkAvailability(this)
                            result.success(a.name)
                        } catch (e: Exception) {
                            result.success("UNKNOWN_ERROR")
                        }
                    }
                    "measureRoom" -> {
                        if (pending != null) {
                            result.error("busy", "A medição já está aberta.", null)
                        } else {
                            pending = result
                            startActivityForResult(
                                Intent(this, ArMeasureActivity::class.java), REQUEST_AR
                            )
                        }
                    }
                    else -> result.notImplemented()
                }
            }
    }

    @Deprecated("Usado para receber o resultado da medição em RA.")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode != REQUEST_AR) {
            super.onActivityResult(requestCode, resultCode, data)
            return
        }
        val r = pending ?: return
        pending = null
        val error = data?.getStringExtra(ArMeasureActivity.EXTRA_ERROR)
        if (error != null) {
            r.success(mapOf("error" to error))
            return
        }
        val corners = data?.getFloatArrayExtra(ArMeasureActivity.EXTRA_CORNERS)
        if (resultCode != RESULT_OK || corners == null) {
            r.success(null)
            return
        }
        val ceiling = data?.getFloatExtra(ArMeasureActivity.EXTRA_CEILING, -1f) ?: -1f
        r.success(
            mapOf(
                "corners" to corners.map { it.toDouble() },
                "ceiling" to (if (ceiling > 0f) ceiling.toDouble() else null),
            )
        )
    }

    companion object {
        private const val REQUEST_AR = 4242
    }
}
