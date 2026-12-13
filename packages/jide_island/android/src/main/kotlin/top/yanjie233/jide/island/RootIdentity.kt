package top.yanjie233.jide.island

internal object RootIdentity {
    fun isRoot(code: Int, output: String): Boolean =
        code == 0 && Regex("(?:^|\\s)uid=0(?:\\(|\\s|$)").containsMatchIn(output)
}
