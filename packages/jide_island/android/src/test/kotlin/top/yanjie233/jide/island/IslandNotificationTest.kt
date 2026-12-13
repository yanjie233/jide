package top.yanjie233.jide.island

import android.app.Notification
import android.content.ComponentName
import org.json.JSONObject
import org.junit.Assert.*
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config
import java.util.TimeZone

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [28], manifest = Config.NONE)
class IslandNotificationTest {
    private val now = 2_000_000_000_000L
    private val context get() = RuntimeEnvironment.getApplication().apply {
        applicationInfo.icon = android.R.drawable.ic_dialog_info
    }
    private fun model(count: Int = 1, title: String = "提醒我测试完整任务名称") =
        IslandPresentation.create((1..count).map {
            IslandTask("$it", if (it == 1) title else "任务$it", 0, now + it * 60_000)
        }, IslandConfig(), now, TimeZone.getTimeZone("UTC"))!!

    @Test fun singleNotificationHasRealBigTextAndPreservesCompleteTaskName() {
        val model = model()
        val notification = IslandEngine.buildTaskNotification(context, model)
        assertEquals(Notification.BigTextStyle::class.java.name, notification.extras.getString(Notification.EXTRA_TEMPLATE))
        assertEquals(model.title, notification.extras.getCharSequence(Notification.EXTRA_TITLE).toString())
        assertEquals(model.expandedText, notification.extras.getCharSequence(Notification.EXTRA_BIG_TEXT).toString())
        val text = JSONObject(notification.extras.getString("miui.focus.param")!!).getJSONObject("param_v2")
            .getJSONObject("param_island").getJSONObject("bigIslandArea")
            .getJSONObject("imageTextInfoLeft").getJSONObject("textInfo")
        assertEquals(model.title, text.getString("title"))
    }

    @Test fun multipleNotificationUsesSystemInboxRowsAndExposesOverflow() {
        val model = model(9)
        val notification = IslandEngine.buildTaskNotification(context, model)
        assertEquals(Notification.InboxStyle::class.java.name, notification.extras.getString(Notification.EXTRA_TEMPLATE))
        assertEquals("9个待办", notification.extras.getCharSequence(Notification.EXTRA_TITLE).toString())
        assertEquals(model.previewLines, notification.extras.getCharSequenceArray(Notification.EXTRA_TEXT_LINES)!!.map { it.toString() })
        assertEquals("预览6项，共9项；查看全部", notification.extras.getCharSequence(Notification.EXTRA_SUMMARY_TEXT).toString())
        assertEquals("查看全部", notification.actions.single().title.toString())
        assertEquals(3_600_000, notification.timeoutAfter)
    }

    @Test fun vendorExpandedCardUsesDocumentedTextSlotsAndPendingIntentAction() {
        val model = model(3)
        val notification = IslandEngine.buildTaskNotification(context, model)
        val param = JSONObject(notification.extras.getString("miui.focus.param")!!).getJSONObject("param_v2")
        assertEquals(model.lines[0], param.getJSONObject("baseInfo").getString("title"))
        assertEquals(model.lines[1], param.getJSONObject("baseInfo").getString("content"))
        assertEquals("卡片预览2项，共3项", param.getJSONObject("hintInfo").getString("content"))
        val key = param.getJSONObject("hintInfo").getJSONObject("actionInfo").getString("action")
        val action = notification.extras.getBundle("miui.focus.actions")!!.getParcelable<Notification.Action>(key)!!
        assertEquals(notification.contentIntent, action.actionIntent)
        assertEquals("查看全部", action.title.toString())
        assertEquals(ComponentName(context.packageName, "top.yanjie233.jide.island.IslandDetailsActivity"),
            shadowOf(notification.contentIntent).savedIntent.component)
    }

    @Test @Config(sdk = [24]) fun productionTaskNotificationStillBuildsAtMinSdk24() {
        val notification = IslandEngine.buildTaskNotification(context, model(2))
        assertEquals(Notification.InboxStyle::class.java.name, notification.extras.getString(Notification.EXTRA_TEMPLATE))
        assertNotNull(notification.contentIntent)
    }

    @Test fun payloadTruncationIsVisibleAndRespectsUtf8BudgetForLongUnicode() {
        val title = "🚀完整任务".repeat(500)
        val notification = IslandEngine.buildTaskNotification(context, model(10, title))
        val payload = notification.extras.getString("miui.focus.param")!!
        assertTrue(payload.toByteArray(Charsets.UTF_8).size <= 3072)
        assertFalse(payload.contains("�"))
        val base = JSONObject(payload).getJSONObject("param_v2").getJSONObject("baseInfo")
        assertTrue(base.getString("title").endsWith("…"))
    }
}
