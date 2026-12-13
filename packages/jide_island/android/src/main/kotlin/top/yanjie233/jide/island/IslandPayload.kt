package top.yanjie233.jide.island

import org.json.JSONObject

internal object IslandPayload {
    const val PIC = "miui.focus.pic_jide"
    const val OPEN_ALL = "miui.focus.action_open_all"
    private const val MAX_BYTES = 3072

    fun json(title: String, detail: String, seconds: Int = 60): String =
        build(title, detail, title, detail, seconds, null, null)

    fun json(model: IslandPresentation, seconds: Int = 3600, openAll: Boolean = true): String =
        build(model.title, model.detail, model.lines.first(),
            model.lines.getOrNull(1) ?: model.detail, seconds,
            if (openAll) model.title else null,
            if (openAll) "卡片预览${model.tasks.size.coerceAtMost(2)}项，共${model.tasks.size}项" else null)

    private fun build(title: String, detail: String, expandedTitle: String, expandedContent: String,
                      seconds: Int, hintTitle: String?, hintContent: String?): String {
        // Official guide pId=2131: baseInfo is shared by the focus card and island expansion.
        // Its linked 20260129 template PDF defines title/content and hintInfo.actionInfo.action;
        // it has no arbitrary task-list field. Full lists use Android InboxStyle and the app screen.
        // https://dev.mi.com/xiaomihyperos/documentation/detail?pId=2131
        var limit = 80
        while (true) {
            fun pic() = JSONObject().put("type", 1).put("pic", PIC)
            val text = JSONObject().put("title", islandPreview(title, limit))
                .put("content", islandPreview(detail, limit)).put("showHighlightColor", false)
            val big = JSONObject().put("imageTextInfoLeft", JSONObject().put("type", 1)
                .put("picInfo", pic()).put("textInfo", text))
            val island = JSONObject().put("islandProperty", 1).put("islandTimeout", seconds.coerceIn(5, 3600))
                .put("highlightColor", "#2854D8").put("bigIslandArea", big)
                .put("smallIslandArea", JSONObject().put("picInfo", pic()))
            val param = JSONObject().put("protocol", 1).put("business", "jide_task")
                .put("updatable", true).put("reopen", "reopen").put("enableFloat", false)
                .put("islandFirstFloat", false).put("filterWhenNoPermission", false)
                .put("timeout", 60).put("ticker", islandPreview(title, limit)).put("tickerPic", PIC)
                .put("aodTitle", islandPreview(title, limit)).put("param_island", island)
                .put("baseInfo", JSONObject().put("type", 1)
                    .put("title", islandPreview(expandedTitle, limit))
                    .put("content", islandPreview(expandedContent, limit)))
            if (hintTitle != null) param.put("hintInfo", JSONObject().put("type", 1)
                .put("title", islandPreview(hintTitle, limit)).put("content", hintContent)
                .put("actionInfo", JSONObject().put("action", OPEN_ALL)))
            val json = JSONObject().put("param_v2", param).toString()
            if (json.toByteArray(Charsets.UTF_8).size <= MAX_BYTES) return json
            check(limit > 10) { "焦点通知参数过大" }
            limit /= 2
        }
    }
}
