package top.yanjie233.jide.island

import org.junit.Assert.*
import org.junit.Test

class IslandPolicyTest {
    private val now = 2_000_000_000_000L
    private fun task(id: String = "one", priority: Int = 0, due: Long = now + 60_000, pending: Boolean = true, fused: Boolean = false) = IslandTask(id, "取快递", priority, due, pending, fused)
    @Test fun selectsImportantTaskInsideWindow() {
        assertEquals("one", IslandPolicy.select(listOf(task()), IslandConfig(), now, false)?.id)
    }
    @Test fun respectsQuietAndNotificationSwitches() {
        val tasks = listOf(task())
        assertNull(IslandPolicy.select(tasks, IslandConfig(enabled = false), now, false))
        assertNull(IslandPolicy.select(tasks, IslandConfig(notifications = false), now, false))
        assertNull(IslandPolicy.select(tasks, IslandConfig(), now, true))
    }
    @Test fun excludesCompletedFusedDistantAndVeryOldTasks() {
        val tasks = listOf(task(pending = false), task(fused = true), task(due = now + 3 * 3_600_000), task(due = now - 25 * 3_600_000))
        assertNull(IslandPolicy.select(tasks, IslandConfig(), now, false))
    }
    @Test fun priorityRuleAndDueDateBreakTies() {
        val tasks = listOf(task("low", 3), task("later", 1, now + 120_000), task("early", 1), task("urgent", 0))
        assertEquals("urgent", IslandPolicy.select(tasks, IslandConfig(), now, false)?.id)
        assertEquals("early", IslandPolicy.select(tasks.take(3), IslandConfig(), now, false)?.id)
        assertNull(IslandPolicy.select(listOf(task(priority = 3)), IslandConfig(), now, false))
        assertEquals("one", IslandPolicy.select(listOf(task(priority = 3)), IslandConfig(onlyImportant = false), now, false)?.id)
    }
}
