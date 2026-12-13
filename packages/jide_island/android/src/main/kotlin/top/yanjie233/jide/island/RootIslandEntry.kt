package top.yanjie233.jide.island

import android.app.Notification
import android.content.Context
import android.os.Build
import android.os.IBinder
import android.os.Looper
import android.os.Process
import androidx.annotation.Keep
import org.json.JSONObject

/** Runs only as uid 0 via the user's local su. No network, settings writes or daemon. */
@Keep
object RootIslandEntry {
    @JvmStatic fun main(args: Array<String>) {
        try {
            check(Process.myUid() == 0) { "root uid required" }
            check(Build.VERSION.SDK_INT >= 26) { "Root 测试通知需要 Android 8.0 及以上" }
            require(args.size == 1)
            val user = args[0].toInt().also { require(it >= 0) }
            if (Looper.myLooper() == null) Looper.prepareMainLooper()
            val threadClass = Class.forName("android.app.ActivityThread")
            val thread = threadClass.getMethod("systemMain").invoke(null)
            val system = threadClass.getMethod("getSystemContext").invoke(thread) as Context
            val context = system.createPackageContext("top.yanjie233.jide", Context.CONTEXT_IGNORE_SECURITY)
            val notification = IslandEngine.buildNotification(context, "Root 调用测试", "本地 root 发送 · 60 秒自动消失", 60, false)
            val binder = Class.forName("android.os.ServiceManager").getMethod("getService", String::class.java)
                .invoke(null, "notification") as IBinder
            val service = Class.forName("android.app.INotificationManager\$Stub").getMethod("asInterface", IBinder::class.java)
                .invoke(null, binder)
            val method = service.javaClass.methods.firstOrNull {
                it.name == "enqueueNotificationWithTag" && it.parameterTypes.contentEquals(arrayOf(
                    String::class.java, String::class.java, String::class.java,
                    Int::class.javaPrimitiveType, Notification::class.java, Int::class.javaPrimitiveType))
            } ?: error("unsupported notification binder signature")
            method.invoke(service, context.packageName, "android", IslandEngine.TAG, IslandEngine.TEST_ID, notification, user)
            println(JSONObject().put("ok", true).put("uid", Process.myUid()).put("posted", true)
                .put("message", "root 已提交通知；超级岛显示仍由 SystemUI 决定"))
        } catch (e: Throwable) {
            val cause = e.cause ?: e
            println(JSONObject().put("ok", false).put("uid", Process.myUid())
                .put("error", (cause.javaClass.simpleName + ": " + cause.message).take(600)))
            kotlin.system.exitProcess(1)
        }
    }
}
