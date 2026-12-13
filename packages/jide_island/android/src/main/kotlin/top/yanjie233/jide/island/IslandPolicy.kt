package top.yanjie233.jide.island

internal data class IslandTask(val id: String, val title: String, val priority: Int, val due: Long, val pending: Boolean = true, val fused: Boolean = false)
internal data class IslandConfig(val enabled: Boolean = true, val notifications: Boolean = true, val onlyImportant: Boolean = true, val hours: Int = 2)
internal object IslandPolicy {
    fun select(tasks: List<IslandTask>, config: IslandConfig, now: Long, quiet: Boolean): List<IslandTask> {
        if (!config.enabled || !config.notifications || quiet) return emptyList()
        val window = config.hours.coerceIn(0, 168) * 3_600_000L
        return tasks.asSequence().filter {
            it.pending && !it.fused && it.title.isNotBlank() && it.due > 0 &&
                it.due >= now - 86_400_000L && it.due <= now + window &&
                (!config.onlyImportant || it.priority <= 1)
        }.sortedWith(compareBy<IslandTask> { it.priority }.thenBy { it.due }.thenBy { it.id })
            .toList()
    }
}
