package top.yanjie233.jide.island

import android.Manifest
import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.drawable.Icon
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Process
import android.provider.Settings
import org.json.JSONObject
import java.util.concurrent.TimeUnit
import kotlin.concurrent.thread

internal object IslandEngine {
    const val TAG = "jide.island"
    const val CHANNEL = "jide_island_tasks"
    const val ID = 2_147_483_640
    const val TEST_ID = 2_147_483_641
    private const val TEST_UNSUPPORTED = "测试通知需要 Android 8.0 及以上；当前系统无法保证 60 秒自动清除。Root 检测仍可使用。"
    private const val PREFS = "jide_island"
    private const val REFRESH = "top.yanjie233.jide.island.REFRESH"
    private fun prefs(c: Context) = c.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
    private fun manager(c: Context) = c.getSystemService(NotificationManager::class.java)

    private fun log(c: Context, message: String) {
        val p = prefs(c)
        val lines = (p.getString("logs", "") ?: "").lines().filter { it.isNotBlank() }.takeLast(49)
        val stamp = java.text.SimpleDateFormat("MM-dd HH:mm:ss", java.util.Locale.US).format(java.util.Date())
        p.edit().putString("logs", (lines + "$stamp $message").joinToString("\n")).apply()
    }

    private fun prop(name: String): String = runCatching {
        val p = ProcessBuilder("/system/bin/getprop", name).start()
        if (!p.waitFor(2, TimeUnit.SECONDS)) { p.destroy(); "" } else p.inputStream.bufferedReader().readText().trim().take(160)
    }.getOrDefault("")

    private fun focus(c: Context): Pair<Boolean?, String?> = try {
        val result = c.contentResolver.call(Uri.parse("content://miui.statusbar.notification.public"),
            "canShowFocus", null, Bundle().apply { putString("package", c.packageName) })
        if (result?.containsKey("canShowFocus") == true) result.getBoolean("canShowFocus") to null
        else null to "查询接口未返回权限值"
    } catch (e: Exception) { null to e.javaClass.simpleName }

    fun diagnostics(c: Context): Map<String, Any?> {
        val permission = focus(c)
        val p = prefs(c)
        val active = runCatching { manager(c).activeNotifications.filter { it.tag == TAG } }.getOrDefault(emptyList())
        return linkedMapOf(
            "manufacturer" to Build.MANUFACTURER, "model" to Build.MODEL,
            "android" to Build.VERSION.RELEASE, "sdk" to Build.VERSION.SDK_INT,
            "hyperOS" to prop("ro.mi.os.version.name"), "miui" to prop("ro.miui.ui.version.name"),
            "islandFeature" to prop("persist.sys.feature.island"),
            "focusProtocol" to runCatching { Settings.System.getInt(c.contentResolver, "notification_focus_protocol", 0) }.getOrDefault(0),
            "focusAllowed" to permission.first, "focusError" to permission.second,
            "notificationsAllowed" to manager(c).areNotificationsEnabled(),
            "channelImportance" to if (Build.VERSION.SDK_INT >= 26) manager(c).getNotificationChannel(CHANNEL)?.importance else null,
            "promotedAllowed" to if (Build.VERSION.SDK_INT >= 36) runCatching { manager(c).canPostPromotedNotifications() }.getOrNull() else null,
            "rootStatus" to p.getString("rootStatus", "尚未检测"),
            "rootOutput" to p.getString("rootOutput", ""),
            "status" to p.getString("status", "等待任务或手动测试"),
            "activeNotifications" to active.size,
            "activeHasFocusPayload" to active.any { it.notification.extras.containsKey("miui.focus.param") },
            "logs" to p.getString("logs", ""),
        )
    }

    private fun createChannel(c: Context) {
        if (Build.VERSION.SDK_INT >= 26) manager(c).createNotificationChannel(
            NotificationChannel(CHANNEL, "小米超级岛与焦点通知", NotificationManager.IMPORTANCE_DEFAULT).apply {
                description = "临近截止的待办与手动测试；是否上岛取决于系统支持和焦点权限"
                setSound(null, null)
                enableVibration(false)
            })
    }

    fun buildNotification(c: Context, title: String, detail: String, seconds: Int, clickable: Boolean = true): Notification {
        val iconId = c.resources.getIdentifier("ic_stat_jide", "drawable", c.packageName)
            .takeIf { it != 0 } ?: c.applicationInfo.icon
        val icon = Icon.createWithResource(c, iconId)
        val builder = if (Build.VERSION.SDK_INT >= 26) Notification.Builder(c, CHANNEL) else Notification.Builder(c)
        builder.setSmallIcon(icon).setContentTitle(title.take(80)).setContentText(detail.take(120))
            .setCategory(Notification.CATEGORY_REMINDER).setOnlyAlertOnce(true)
            .setOngoing(true).setShowWhen(false).setVisibility(Notification.VISIBILITY_PRIVATE)
        if (Build.VERSION.SDK_INT >= 26) builder.setTimeoutAfter(seconds * 1000L)
        if (clickable) c.packageManager.getLaunchIntentForPackage(c.packageName)?.let {
            builder.setContentIntent(PendingIntent.getActivity(c, 910, it, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE))
        }
        if (Build.VERSION.SDK_INT >= 36) {
            // This request is advisory; canPostPromotedNotifications() remains a separate system gate.
            builder.setShortCriticalText(title.take(7))
            builder.addExtras(Bundle().apply { putBoolean("android.requestPromotedOngoing", true) })
        }
        builder.addExtras(Bundle().apply {
            putString("miui.focus.param", IslandPayload.json(title, detail, seconds))
            putBundle("miui.focus.pics", Bundle().apply { putParcelable(IslandPayload.PIC, icon) })
        })
        return builder.build()
    }

    fun buildTaskNotification(c: Context, model: IslandPresentation): Notification {
        val iconId = c.resources.getIdentifier("ic_stat_jide", "drawable", c.packageName)
            .takeIf { it != 0 } ?: c.applicationInfo.icon
        val icon = Icon.createWithResource(c, iconId)
        val builder = if (Build.VERSION.SDK_INT >= 26) Notification.Builder(c, CHANNEL) else Notification.Builder(c)
        val openAll = PendingIntent.getActivity(c, 912, Intent(c, IslandDetailsActivity::class.java),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
        val action = Notification.Action.Builder(icon, "查看全部", openAll).build()
        builder.setSmallIcon(icon).setContentTitle(islandPreview(model.title, 160))
            .setContentText(model.detail).setContentIntent(openAll).addAction(action)
            .setCategory(Notification.CATEGORY_REMINDER).setOnlyAlertOnce(true)
            .setOngoing(true).setShowWhen(false).setVisibility(Notification.VISIBILITY_PRIVATE)
        if (model.inbox) {
            val style = Notification.InboxStyle().setBigContentTitle(model.title).setSummaryText(model.summary)
            model.previewLines.forEach { style.addLine(islandPreview(it, 240)) }
            builder.setStyle(style)
        } else {
            builder.setStyle(Notification.BigTextStyle().setBigContentTitle(islandPreview(model.title, 160))
                .bigText(islandPreview(model.expandedText, 4000)).setSummaryText(model.summary))
        }
        if (Build.VERSION.SDK_INT >= 26) builder.setTimeoutAfter(3_600_000L)
        if (Build.VERSION.SDK_INT >= 36) {
            builder.setShortCriticalText(islandPreview(model.title, 7))
            builder.addExtras(Bundle().apply { putBoolean("android.requestPromotedOngoing", true) })
        }
        builder.addExtras(Bundle().apply {
            putString("miui.focus.param", IslandPayload.json(model))
            putBundle("miui.focus.pics", Bundle().apply { putParcelable(IslandPayload.PIC, icon) })
            putBundle("miui.focus.actions", Bundle().apply { putParcelable(IslandPayload.OPEN_ALL, action) })
        })
        return builder.build()
    }

    fun synchronize(c: Context, snapshot: String): Map<String, Any?> {
        require(snapshot.toByteArray().size <= 2_000_000) { "任务快照过大" }
        JSONObject(snapshot) // validate before replacing the last snapshot
        check(prefs(c).edit().putString("snapshot", snapshot).commit()) { "无法保存岛任务快照" }
        refresh(c)
        return mapOf("ok" to true)
    }

    fun currentPresentation(c: Context, now: Long = System.currentTimeMillis()): IslandPresentation? =
        prefs(c).getString("snapshot", null)?.let {
            runCatching { IslandSnapshot.parse(it, now).presentation(now) }.getOrNull()
        }

    fun refresh(c: Context) {
        val p = prefs(c)
        val now = System.currentTimeMillis()
        val snapshot = p.getString("snapshot", null)?.let {
            runCatching { IslandSnapshot.parse(it, now) }.getOrNull()
        } ?: return
        val config = snapshot.config
        val tasks = snapshot.tasks
        val model = snapshot.presentation(now)
        val permission = focus(c).first
        val allowed = manager(c).areNotificationsEnabled() && permission == true
        val active = manager(c).activeNotifications.any { it.id == ID && it.tag == TAG }
        when (IslandRefreshAction.decide(if (allowed) model else null, p.getString("signature", null), active)) {
            IslandRefreshAction.CANCEL -> {
                manager(c).cancel(TAG, ID)
                p.edit().remove("signature").putString("status", when {
                    !config.enabled -> "自动超级岛已关闭"
                    !config.notifications || !manager(c).areNotificationsEnabled() -> "通知未开启"
                    snapshot.quiet -> "静默时段，已撤下任务岛"
                    permission != true -> "焦点权限未确认；可手动测试并复制日志"
                    else -> "暂无符合规则的任务"
                }).apply()
            }
            IslandRefreshAction.POST -> {
                createChannel(c)
                manager(c).notify(TAG, ID, buildTaskNotification(c, model!!))
                p.edit().putString("signature", model.signature)
                    .putString("status", "已提交${model.tasks.size}项任务；展开预览，点击查看全部；是否上岛请看状态栏").apply()
            }
            IslandRefreshAction.KEEP -> Unit
        }
        val alarm = c.getSystemService(AlarmManager::class.java)
        val pending = PendingIntent.getBroadcast(c, 911, Intent(c, IslandRefreshReceiver::class.java).setAction(REFRESH),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
        if (config.enabled && config.notifications && tasks.any { it.pending && !it.fused && it.due > now - 86_400_000 }) {
            alarm.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, now + 15 * 60_000, pending)
        } else alarm.cancel(pending)
    }

    fun postTest(c: Context): Map<String, Any?> {
        if (Build.VERSION.SDK_INT < 26) return mapOf("ok" to false, "message" to TEST_UNSUPPORTED)
        if (!manager(c).areNotificationsEnabled()) return mapOf("ok" to false, "message" to "请先在系统设置开启记得通知")
        createChannel(c)
        if (Build.VERSION.SDK_INT >= 26 && manager(c).getNotificationChannel(CHANNEL)?.importance == 0)
            return mapOf("ok" to false, "message" to "超级岛通知渠道已关闭，请在系统通知设置中开启")
        manager(c).notify(TAG, TEST_ID, buildNotification(c, "超级岛测试", "记得 · 60 秒后自动消失", 60))
        log(c, "普通测试：notify 已返回；未据此断言上岛成功")
        return mapOf("ok" to true, "message" to "测试通知已提交，请看状态栏；60 秒后自动消失")
    }

    fun clear(c: Context): Map<String, Any?> {
        manager(c).cancel(TAG, ID)
        manager(c).cancel(TAG, TEST_ID)
        prefs(c).edit().remove("signature").apply()
        log(c, "已清除记得的岛通知与测试通知")
        return mapOf("ok" to true, "message" to "已清除；符合规则的任务会在下次刷新时重新提交")
    }

    private fun shell(command: String, seconds: Long): Pair<Int, String> {
        val args = if (Build.TYPE == "userdebug" && java.io.File("/system/xbin/su").exists())
            arrayOf("/system/xbin/su", "0", "sh", "-c", command) else arrayOf("su", "-c", command)
        val process = ProcessBuilder(*args).redirectErrorStream(true).start()
        val output = StringBuilder()
        val reader = thread(isDaemon = true) {
            runCatching {
                process.inputStream.bufferedReader().useLines { lines -> lines.forEach {
                    synchronized(output) { if (output.length < 12_000) output.append(it.take(600)).append('\n') }
                }}
            }
        }
        val deadline = android.os.SystemClock.elapsedRealtime() + seconds * 1000
        var finished = false
        while (android.os.SystemClock.elapsedRealtime() < deadline) {
            if (runCatching { process.exitValue() }.isSuccess) { finished = true; break }
            Thread.sleep(75)
        }
        if (!finished) process.destroy()
        reader.join(500)
        return (if (finished) process.exitValue() else -1) to synchronized(output) { output.toString().trim().take(12_000) }
    }

    fun root(c: Context, post: Boolean): Map<String, Any?> {
        if (post && Build.VERSION.SDK_INT < 26) return mapOf("ok" to false, "message" to TEST_UNSUPPORTED)
        // All shell commands and identifiers are internal constants. No user text enters the shell.
        val outcome = runCatching {
            if (post) {
                createChannel(c)
                check(manager(c).areNotificationsEnabled()) { "请先开启通知权限" }
                val apk = "'" + c.applicationInfo.sourceDir.replace("'", "'\"'\"'") + "'"
                val user = Process.myUid() / 100_000
                shell("CLASSPATH=$apk /system/bin/app_process /system/bin top.yanjie233.jide.island.RootIslandEntry $user", 25)
            } else shell("id", 25)
        }
        val (code, output) = outcome.getOrElse { -2 to (it.javaClass.simpleName + ": " + it.message) }
        val ok = if (post) code == 0 && runCatching { JSONObject(output.lineSequence().last()).optBoolean("ok") }.getOrDefault(false)
            else RootIdentity.isRoot(code, output)
        val message = when {
            ok && post -> "root 已提交测试通知，是否上岛请查看状态栏"
            ok -> "已获得本地 root（uid=0）；不代表超级岛白名单已放行"
            code == -1 -> "root 等待超时，请检查 root 管理器授权后重试"
            else -> "root 调用失败，请复制下面的诊断日志"
        }
        prefs(c).edit().putString("rootStatus", message).putString("rootOutput", output).apply()
        log(c, "${if (post) "root 发送" else "root 检测"} exit=$code $message\n${output.take(1600)}")
        return mapOf("ok" to ok, "message" to message)
    }
}
