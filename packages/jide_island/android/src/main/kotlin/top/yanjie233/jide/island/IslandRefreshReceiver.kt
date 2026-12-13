package top.yanjie233.jide.island

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

class IslandRefreshReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val pending = goAsync()
        JideIslandPlugin.worker.execute {
            try { IslandEngine.refresh(context.applicationContext) }
            catch (_: Exception) { /* Keep system broadcast failures outside SystemUI/app main thread. */ }
            finally { pending.finish() }
        }
    }
}
