package com.athloncity.athlon_launcher

import android.app.Activity
import android.content.Intent
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    private val ioExecutor = Executors.newSingleThreadExecutor()
    private var pendingImport: MethodChannel.Result? = null
    private lateinit var game: SmrpGame

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        game = SmrpGame(this)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "athloncity/smrp_game")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "status" -> result.success(game.status())
                    "importCache" -> pickCache(result)
                    "play" -> {
                        val host = call.argument<String>("host").orEmpty()
                        val port = call.argument<Int>("port") ?: 0
                        val nickname = call.argument<String>("nickname").orEmpty()
                        try {
                            check(pendingImport == null) { "Wait for the game files to finish importing." }
                            game.play(host, port, nickname)
                            result.success(null)
                        } catch (error: Exception) {
                            result.error("launch_failed", error.message, null)
                        }
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun pickCache(result: MethodChannel.Result) {
        if (pendingImport != null || game.status() != "cacheRequired") {
            result.error("import_unavailable", "The game files cannot be imported right now.", null)
            return
        }
        try {
            pendingImport = result
            startActivityForResult(
                Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                    addCategory(Intent.CATEGORY_OPENABLE)
                    type = "application/zip"
                    putExtra(Intent.EXTRA_MIME_TYPES, arrayOf("application/zip", "application/octet-stream"))
                },
                IMPORT_CACHE,
            )
        } catch (error: Exception) {
            pendingImport = null
            result.error("import_unavailable", error.message, null)
        }
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != IMPORT_CACHE) return
        val result = pendingImport ?: return
        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null) {
            pendingImport = null
            result.success(false)
            return
        }
        ioExecutor.execute {
            val outcome = runCatching {
                val input = checkNotNull(contentResolver.openInputStream(uri)) {
                    "Could not open the selected ZIP."
                }
                input.use { game.importCache(it) }
            }
            runOnUiThread {
                pendingImport = null
                outcome.fold(
                    onSuccess = { result.success(true) },
                    onFailure = { result.error("import_failed", it.message, null) },
                )
            }
        }
    }

    override fun onDestroy() {
        ioExecutor.shutdown()
        super.onDestroy()
    }

    private companion object {
        const val IMPORT_CACHE = 2401
    }
}
