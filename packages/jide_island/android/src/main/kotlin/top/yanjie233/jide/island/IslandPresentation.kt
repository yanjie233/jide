package top.yanjie233.jide.island

import java.security.MessageDigest
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import java.util.TimeZone

internal data class IslandPresentation(
    val tasks: List<IslandTask>,
    val title: String,
    val detail: String,
    val lines: List<String>,
    val previewLines: List<String>,
    val summary: String,
    val signature: String,
) {
    val inbox: Boolean get() = tasks.size > 1
    val expandedText: String get() = lines.joinToString("\n")

    companion object {
        // AOSP Notification.InboxStyle: seven row views, minus one when actions are present.
        // https://github.com/aosp-mirror/platform_frameworks_base/blob/android-7.0.0_r1/core/java/android/app/Notification.java
        const val PREVIEW_LIMIT = 6

        fun create(tasks: List<IslandTask>, config: IslandConfig, now: Long,
                   zone: TimeZone = TimeZone.getDefault()): IslandPresentation? {
            val first = tasks.firstOrNull() ?: return null
            val copy = tasks.toList()
            val format = SimpleDateFormat("MM-dd HH:mm", Locale.CHINA).apply { timeZone = zone }
            val lines = copy.map { "${format.format(Date(it.due))} · ${it.title}" }
            val title = if (copy.size == 1) first.title else "${copy.size}个待办"
            val detail = if (copy.size == 1) {
                val minutes = (first.due - now) / 60_000
                if (first.due <= now) "已到期 · 打开记得处理" else if (minutes == 0L) "即将到期" else "$minutes 分钟后到期"
            } else {
                val hours = config.hours.coerceIn(0, 168)
                if (hours == 0) "已到期" else "${hours}小时内" + if (copy.any { it.due < now }) "·含逾期" else ""
            }
            val preview = lines.take(PREVIEW_LIMIT)
            val summary = if (copy.size > preview.size) "预览${preview.size}项，共${copy.size}项；查看全部"
                else "共${copy.size}项；查看全部"
            // Length-prefixed fields prevent delimiter collisions. All tasks participate, including
            // entries outside the system preview, so editing/removing those also refreshes the island.
            val fields = listOf("presentation-v2", title, detail, zone.id) + copy.flatMap {
                listOf(it.id, it.title, it.priority.toString(), it.due.toString())
            }
            val bytes = fields.joinToString("") { "${it.length}:$it" }.toByteArray(Charsets.UTF_8)
            val signature = MessageDigest.getInstance("SHA-256").digest(bytes)
                .joinToString("") { "%02x".format(it.toInt() and 0xff) }
            return IslandPresentation(copy, title, detail, lines, preview, summary, signature)
        }
    }
}

/** Notification previews are bounded; the stored task and full-detail screen retain original text. */
internal fun islandPreview(text: String, maxCodePoints: Int): String {
    val value = text.replace('\n', ' ').replace('\r', ' ')
    if (value.codePointCount(0, value.length) <= maxCodePoints) return value
    return value.substring(0, value.offsetByCodePoints(0, maxCodePoints - 1)) + "…"
}

internal enum class IslandRefreshAction {
    POST, KEEP, CANCEL;

    companion object {
        fun decide(model: IslandPresentation?, signature: String?, active: Boolean): IslandRefreshAction =
            if (model == null) CANCEL else if (model.signature != signature || !active) POST else KEEP
    }
}
