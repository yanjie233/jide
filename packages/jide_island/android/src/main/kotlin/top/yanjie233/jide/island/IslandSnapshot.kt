package top.yanjie233.jide.island

import org.json.JSONArray
import org.json.JSONObject
import java.util.Calendar

/** Shared by refresh and the full list so eligibility never differs between the two surfaces. */
internal data class IslandSnapshot(val tasks: List<IslandTask>, val config: IslandConfig, val quiet: Boolean) {
    fun presentation(now: Long): IslandPresentation? =
        IslandPresentation.create(IslandPolicy.select(tasks, config, now, quiet), config, now)

    companion object {
        fun parse(json: String, now: Long): IslandSnapshot {
            val snap = JSONObject(json)
            val config = IslandConfig(snap.optBoolean("enabled", true), snap.optBoolean("notifications", true),
                snap.optBoolean("onlyImportant", true), snap.optInt("hours", 2).coerceIn(0, 168))
            val minute = Calendar.getInstance().apply { timeInMillis = now }.let {
                it.get(Calendar.HOUR_OF_DAY) * 60 + it.get(Calendar.MINUTE)
            }
            val start = snap.optInt("quietStart", 1380)
            val end = snap.optInt("quietEnd", 450)
            val quiet = snap.optBoolean("quiet", true) && when {
                start == end -> true
                start > end -> minute >= start || minute < end
                else -> minute >= start && minute < end
            }
            val array = snap.optJSONArray("tasks") ?: JSONArray()
            val tasks = (0 until array.length()).mapNotNull { i -> array.optJSONObject(i)?.let {
                IslandTask(it.optString("id"), it.optString("title"), it.optInt("priority", 3),
                    it.optLong("due", 0), it.optBoolean("pending", true), it.optBoolean("fused", false))
            }}
            return IslandSnapshot(tasks, config, quiet)
        }
    }
}
