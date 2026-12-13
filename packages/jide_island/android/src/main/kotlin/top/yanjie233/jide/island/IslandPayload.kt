package top.yanjie233.jide.island

import org.json.JSONObject

internal object IslandPayload {
    const val PIC = "miui.focus.pic_jide"
    fun json(title: String, detail: String, seconds: Int = 60): String {
        fun pic() = JSONObject().put("type", 1).put("pic", PIC)
        val text = JSONObject().put("title", title.take(4)).put("content", detail.take(8))
            .put("showHighlightColor", false)
        val big = JSONObject().put("imageTextInfoLeft", JSONObject().put("type", 1)
            .put("picInfo", pic()).put("textInfo", text))
        val island = JSONObject().put("islandProperty", 1).put("islandTimeout", seconds.coerceIn(5, 3600))
            .put("highlightColor", "#2854D8").put("bigIslandArea", big)
            .put("smallIslandArea", JSONObject().put("picInfo", pic()))
        val param = JSONObject().put("protocol", 1).put("business", "jide_task")
            .put("updatable", true).put("reopen", "reopen").put("enableFloat", false)
            .put("islandFirstFloat", false).put("filterWhenNoPermission", false)
            .put("timeout", 60).put("ticker", title.take(16)).put("tickerPic", PIC)
            .put("aodTitle", title.take(32)).put("param_island", island)
            .put("baseInfo", JSONObject().put("type", 2).put("title", title.take(80)).put("content", detail.take(120)))
        return JSONObject().put("param_v2", param).toString().also {
            require(it.toByteArray(Charsets.UTF_8).size <= 3072)
        }
    }
}
