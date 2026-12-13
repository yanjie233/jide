package top.yanjie233.jide.island

import org.junit.Assert.*
import org.junit.Test
import java.util.Calendar
import java.util.GregorianCalendar
import java.util.TimeZone

class IslandPresentationTest {
    private val zone = TimeZone.getTimeZone("UTC")
    private val now = GregorianCalendar(zone).apply {
        clear()
        set(2026, Calendar.DECEMBER, 13, 10, 0)
    }.timeInMillis
    private fun task(id: String, minutes: Int = 30, title: String = "任务$id") =
        IslandTask(id, title, 0, now + minutes * 60_000L)
    private fun present(tasks: List<IslandTask>) =
        IslandPresentation.create(tasks, IslandConfig(), now, zone)!!

    @Test fun singleTaskKeepsItsNameAndFullDueTime() {
        val title = "提醒我测试完整任务名称"
        val model = present(listOf(task("a", title = title)))
        assertEquals(title, model.title)
        assertEquals("12-13 10:30 · $title", model.lines.single())
        assertFalse(model.inbox)
        assertTrue(model.expandedText.contains(title))
        assertTrue(model.expandedText.contains("12-13 10:30"))
    }

    @Test fun multipleTasksUseCountAndEveryTimeTitleLine() {
        val tasks = listOf(task("a"), task("b", 60))
        val model = present(tasks)
        assertEquals("2个待办", model.title)
        assertEquals("2小时内", model.detail)
        assertTrue(model.inbox)
        assertEquals(listOf("12-13 10:30 · 任务a", "12-13 11:00 · 任务b"), model.lines)
        assertEquals(tasks, model.tasks)
    }

    @Test fun notificationPreviewHonorsSixRowsAndKeepsEveryTaskForOpenAll() {
        val tasks = (1..9).map { task("$it") }
        val model = present(tasks)
        assertEquals(6, model.previewLines.size)
        assertEquals(9, model.tasks.size)
        assertEquals(9, model.lines.size)
        assertEquals("预览6项，共9项；查看全部", model.summary)
        assertEquals("12-13 10:30 · 任务9", model.lines.last())
    }

    @Test fun overdueTasksAreExplicitInTheCountWindow() {
        val model = present(listOf(task("old", -30), task("new")))
        assertEquals("2小时内·含逾期", model.detail)
    }

    @Test fun noTasksProducesCancellationInsteadOfAnEmptyNotification() {
        assertNull(IslandPresentation.create(emptyList(), IslandConfig(), now, zone))
        assertEquals(IslandRefreshAction.CANCEL, IslandRefreshAction.decide(null, "old", true))
    }

    @Test fun changesAfterFirstTaskIncludingBeyondPreviewTriggerRefresh() {
        val tasks = (1..9).map { task("$it") }
        val original = present(tasks)
        val firstUnchanged = tasks.first()
        val edits = listOf(
            tasks.dropLast(1),
            tasks + task("10"),
            tasks.dropLast(1) + tasks.last().copy(title = "修改第九项"),
            tasks.dropLast(1) + tasks.last().copy(due = now + 31 * 60_000),
            tasks.dropLast(1) + tasks.last().copy(priority = 1),
        )
        for (changed in edits) {
            assertEquals(firstUnchanged, changed.first())
            assertEquals(IslandRefreshAction.POST,
                IslandRefreshAction.decide(present(changed), original.signature, true))
        }
        assertEquals(IslandRefreshAction.KEEP,
            IslandRefreshAction.decide(present(tasks), original.signature, true))
        assertEquals(IslandRefreshAction.POST,
            IslandRefreshAction.decide(present(tasks), original.signature, false))
    }

    @Test fun removalSwitchesFromSummaryToSingleNameThenCancels() {
        val a = task("a")
        val b = task("b")
        val multiple = present(IslandPolicy.select(listOf(a, b), IslandConfig(), now, false))
        val remaining = present(IslandPolicy.select(listOf(a.copy(pending = false), b), IslandConfig(), now, false))
        assertEquals("任务b", remaining.title)
        assertEquals(IslandRefreshAction.POST,
            IslandRefreshAction.decide(remaining, multiple.signature, true))
        val empty = IslandPresentation.create(
            IslandPolicy.select(listOf(a.copy(pending = false), b.copy(pending = false)), IslandConfig(), now, false),
            IslandConfig(), now, zone)
        assertEquals(IslandRefreshAction.CANCEL, IslandRefreshAction.decide(empty, remaining.signature, true))
    }
}
