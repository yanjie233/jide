package top.yanjie233.jide.island

import org.junit.Assert.*
import org.junit.Test

class IslandPolicyTest {
    private val now = 2_000_000_000_000L
    private fun task(id: String = "one", priority: Int = 0, due: Long = now + 60_000, pending: Boolean = true, fused: Boolean = false) = IslandTask(id, "取快递", priority, due, pending, fused)

    @Test fun singleTaskRemainsAnIndependentSelection() {
        val one = task()
        assertEquals(listOf(one), IslandPolicy.select(listOf(one), IslandConfig(), now, false))
    }

    @Test fun selectsEveryEligibleTaskInStablePriorityOrder() {
        val urgent = task("urgent", 0, now + 120_000)
        val early = task("early", 1)
        val later = task("later", 1, now + 120_000)
        assertEquals(listOf(urgent, early, later),
            IslandPolicy.select(listOf(later, early, urgent), IslandConfig(), now, false))
    }

    @Test fun respectsQuietAndNotificationSwitches() {
        val tasks = listOf(task())
        assertEquals(emptyList<IslandTask>(), IslandPolicy.select(tasks, IslandConfig(enabled = false), now, false))
        assertEquals(emptyList<IslandTask>(), IslandPolicy.select(tasks, IslandConfig(notifications = false), now, false))
        assertEquals(emptyList<IslandTask>(), IslandPolicy.select(tasks, IslandConfig(), now, true))
    }

    @Test fun countsOnlyTasksThatPassEveryExistingRuleIncludingWindowBoundaries() {
        val oldest = task("oldest", due = now - 86_400_000)
        val latest = task("latest", due = now + 2 * 3_600_000)
        val excluded = listOf(task("completed", pending = false), task("fused", fused = true),
            task("far", due = latest.due + 1), task("old", due = oldest.due - 1),
            task("normal", priority = 3), task("undated", due = 0), task("blank").copy(title = "  "))
        assertEquals(listOf(oldest, latest),
            IslandPolicy.select(excluded + latest + oldest, IslandConfig(), now, false))
    }

    @Test fun allPrioritiesCanBeIncludedAndIdsBreakEqualDueTies() {
        val a = task("a", 3)
        val b = task("b", 3)
        assertEquals(emptyList<IslandTask>(), IslandPolicy.select(listOf(a, b), IslandConfig(), now, false))
        assertEquals(listOf(a, b),
            IslandPolicy.select(listOf(b, a), IslandConfig(onlyImportant = false), now, false))
    }

    @Test fun cancellingOneTaskLeavesOtherEligibleTasksAndCancellingAllClearsSelection() {
        val a = task("a")
        val b = task("b")
        assertEquals(listOf(a, b), IslandPolicy.select(listOf(a, b), IslandConfig(), now, false))
        assertEquals(listOf(b), IslandPolicy.select(listOf(a.copy(pending = false), b), IslandConfig(), now, false))
        assertEquals(emptyList<IslandTask>(),
            IslandPolicy.select(listOf(a.copy(pending = false), b.copy(pending = false)), IslandConfig(), now, false))
    }
}
