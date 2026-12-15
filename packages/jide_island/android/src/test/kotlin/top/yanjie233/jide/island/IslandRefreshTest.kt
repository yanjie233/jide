package top.yanjie233.jide.island

import android.app.NotificationManager
import android.content.Context

import android.database.Cursor
import android.net.Uri
import android.os.Bundle
import android.os.Looper
import android.os.SystemClock
import android.view.View
import android.view.ViewGroup
import android.widget.TextView
import org.json.JSONArray
import org.json.JSONObject
import org.junit.Assert.*
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config
import org.robolectric.shadows.ShadowContentResolver
import org.robolectric.shadows.ShadowSystemClock
import java.time.Duration
import android.content.ContentProvider
import android.content.ContentValues

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [28], instrumentedPackages = ["top.yanjie233.jide.island"])
class IslandRefreshTest {
    private val now = 1_800_000_000_000L
    @Before fun setClock() {
        SystemClock.setCurrentTimeMillis(now)
    }
    private val context get() = RuntimeEnvironment.getApplication().apply {
        applicationInfo.icon = android.R.drawable.ic_dialog_info
    }
    private val notifications get() = context.getSystemService(NotificationManager::class.java)
    private fun task(id: Int, title: String = "任务$id", pending: Boolean = true, due: Long = now + id * 60_000L,
                     priority: Int = 0, fused: Boolean = false) = JSONObject()
        .put("id", "$id").put("title", title).put("priority", priority).put("due", due)
        .put("pending", pending).put("fused", fused)
    private fun sync(tasks: List<JSONObject>, quiet: Boolean = false) {
        ShadowContentResolver.registerProviderInternal("miui.statusbar.notification.public", AllowedFocusProvider())
        val snapshot = JSONObject().put("enabled", true).put("notifications", true)
            .put("quiet", quiet).put("quietStart", 0).put("quietEnd", 0)
            .put("tasks", JSONArray(tasks))
        IslandEngine.synchronize(context, snapshot.toString())
    }
    private fun active() = notifications.activeNotifications.single { it.tag == IslandEngine.TAG && it.id == IslandEngine.ID }.notification
    private fun text(view: View): List<String> = when (view) {
        is TextView -> listOf(view.text.toString())
        is ViewGroup -> (0 until view.childCount).flatMap { text(view.getChildAt(it)) }
        else -> emptyList()
    }

    @Test fun actualRefreshIncludesAllTasksThenUpdatesWhenSecondTaskChanges() {
        sync(listOf(task(1), task(2)))
        assertEquals("2个待办", active().extras.getCharSequence("android.title").toString())
        sync(listOf(task(1), task(2, "第二项已修改")))
        assertTrue(active().extras.getCharSequenceArray("android.textLines")!![1].contains("第二项已修改"))
        sync(listOf(task(1), task(2), task(3)))
        assertEquals("3个待办", active().extras.getCharSequence("android.title").toString())
    }

    @Test fun cancellingTasksMovesToSingleTaskThenRemovesNotification() {
        sync(listOf(task(1), task(2)))
        sync(listOf(task(1, pending = false), task(2)))
        assertEquals("任务2", active().extras.getCharSequence("android.title").toString())
        sync(emptyList())
        assertTrue(notifications.activeNotifications.none { it.id == IslandEngine.ID })
    }

    @Test fun actualRefreshAppliesTimePriorityQuietAndStatusFiltersBeforeCounting() {
        sync(listOf(task(1), task(2, priority = 3), task(3, pending = false), task(4, fused = true),
            task(5, due = now + 3 * 3_600_000), task(6, due = now - 25 * 3_600_000)))
        assertEquals("任务1", active().extras.getCharSequence("android.title").toString())
        sync(listOf(task(1)), quiet = true)
        assertTrue(notifications.activeNotifications.none { it.id == IslandEngine.ID })
    }

    @Test fun openDetailsRefreshesWhenTimeWindowChangesWithoutNewSnapshot() {
        sync(listOf(task(1), task(2), task(3, due = now + 2 * 3_600_000L + 60_000)))
        val controller = Robolectric.buildActivity(IslandDetailsActivity::class.java).setup()
        val activity = controller.get()
        try {
            assertFalse(text(activity.window.decorView).any { it.contains("任务3") })
            ShadowSystemClock.advanceBy(Duration.ofMinutes(2))
            IslandEngine.refresh(context)
            assertEquals("3个待办", active().extras.getCharSequence("android.title").toString())
            shadowOf(Looper.getMainLooper()).idle()
            assertTrue(text(activity.window.decorView).any { it.contains("任务3") })
        } finally {
            controller.pause().stop().destroy()
        }
    }

    @Test fun openDetailsRecalculatesTimeWhileResumedAndStopsWhilePaused() {
        sync(listOf(task(1, due = now - 86_400_000L + 60_000)))
        val controller = Robolectric.buildActivity(IslandDetailsActivity::class.java).setup()
        val activity = controller.get()
        try {
            assertTrue(text(activity.window.decorView).any { it.contains("任务1") })
            controller.pause()
            shadowOf(Looper.getMainLooper()).idleFor(Duration.ofMinutes(2))
            assertTrue(text(activity.window.decorView).any { it.contains("任务1") })
            controller.resume()
            assertFalse(text(activity.window.decorView).any { it.contains("任务1") })
            sync(listOf(task(2, due = now - 86_400_000L + 180_000)))
            shadowOf(Looper.getMainLooper()).idle()
            assertTrue(text(activity.window.decorView).any { it.contains("任务2") })
            shadowOf(Looper.getMainLooper()).idleFor(Duration.ofMinutes(2))
            assertFalse(text(activity.window.decorView).any { it.contains("任务2") })
        } finally {
            controller.pause().stop().destroy()
        }
    }

    @Test fun unchangedPresentationKeepsExistingContentWhileForegroundTimerRuns() {
        sync(listOf(task(1, due = now + 600_000), task(2, due = now + 1_200_000)))
        val controller = Robolectric.buildActivity(IslandDetailsActivity::class.java).setup()
        val activity = controller.get()
        try {
            val content = activity.findViewById<ViewGroup>(android.R.id.content).getChildAt(0)
            shadowOf(Looper.getMainLooper()).idleFor(Duration.ofMinutes(2))
            assertSame(content, activity.findViewById<ViewGroup>(android.R.id.content).getChildAt(0))
        } finally {
            controller.pause().stop().destroy()
        }
    }

    @Test fun detailsSeparateTimeFromSelectableTitlesAndKeepPunctuation() {
        val title = "在南门 · 取件 · 记得带证件"
        sync(listOf(task(1, title), task(2)))
        val controller = Robolectric.buildActivity(IslandDetailsActivity::class.java).setup()
        try {
            val visible = text(controller.get().window.decorView)
            assertTrue(visible.contains(title))
            assertTrue(visible.contains("任务2"))
            assertTrue(visible.any { Regex("\\d{2}-\\d{2} \\d{2}:\\d{2}").matches(it) })
        } finally {
            controller.pause().stop().destroy()
        }
    }

    @Test fun openAllReadsEveryTaskFromSnapshotWithLongTextAndReflectsCancellation() {
        val title = "完整标题".repeat(30)
        sync((1..9).map { task(it, if (it == 9) title else "任务$it") })
        val pending = active().contentIntent
        assertNotNull(pending)
        val info = context.packageManager.getActivityInfo(shadowOf(pending).savedIntent.component!!, 0)
        assertFalse(info.exported)
        val activity = Robolectric.buildActivity(IslandDetailsActivity::class.java, shadowOf(pending).savedIntent)
            .setup().get()
        val visible = text(activity.window.decorView)
        assertTrue(visible.any { it.contains(title) })
        assertTrue(visible.any { it.contains("任务8") })
        sync((1..8).map { task(it) })
        shadowOf(android.os.Looper.getMainLooper()).idle()
        assertFalse(text(activity.window.decorView).any { it.contains(title) })
    }
}

class AllowedFocusProvider : ContentProvider() {
    override fun onCreate() = true
    override fun call(method: String, arg: String?, extras: Bundle?): Bundle = Bundle().apply { putBoolean("canShowFocus", true) }
    override fun query(uri: Uri, projection: Array<out String>?, selection: String?, selectionArgs: Array<out String>?, sortOrder: String?): Cursor? = null
    override fun getType(uri: Uri): String? = null
    override fun insert(uri: Uri, values: ContentValues?): Uri? = null
    override fun delete(uri: Uri, selection: String?, selectionArgs: Array<out String>?): Int = 0
    override fun update(uri: Uri, values: ContentValues?, selection: String?, selectionArgs: Array<out String>?): Int = 0
}
