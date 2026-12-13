package top.yanjie233.jide.island

import android.os.Handler
import android.os.Looper
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors

class JideIslandPlugin : FlutterPlugin {
    companion object {
        internal val worker = Executors.newSingleThreadExecutor()
        private val rootWorker = Executors.newSingleThreadExecutor()
    }
    private var channel: MethodChannel? = null
    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        val context = binding.applicationContext
        channel = MethodChannel(binding.binaryMessenger, "jide/island").also { channel ->
            channel.setMethodCallHandler { call, result ->
                val executor = if (call.method == "rootCheck" || call.method == "rootTest") rootWorker else worker
                executor.execute {
                    try {
                        val value = when (call.method) {
                            "diagnostics" -> IslandEngine.diagnostics(context)
                            "sync" -> IslandEngine.synchronize(context, call.argument<String>("snapshot") ?: "{}")
                            "test" -> IslandEngine.postTest(context)
                            "rootCheck" -> IslandEngine.root(context, false)
                            "rootTest" -> IslandEngine.root(context, true)
                            "clear" -> IslandEngine.clear(context)
                            else -> null
                        }
                        Handler(Looper.getMainLooper()).post {
                            if (value == null) result.notImplemented() else result.success(value)
                        }
                    } catch (e: Exception) {
                        Handler(Looper.getMainLooper()).post {
                            result.error("island_error", "${e.javaClass.simpleName}: ${e.message}", null)
                        }
                    }
                }
            }
        }
    }
    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        channel?.setMethodCallHandler(null)
        channel = null
    }
}
