package top.yanjie233.jide.island

import android.content.ContextWrapper
import org.junit.Assert.*
import org.junit.Test

class IslandLegacyTest {
    @Test fun ordinaryTestRejectsUnsupportedSdkBeforeAccessingContext() {
        val result = IslandEngine.postTest(ContextWrapper(null))
        assertEquals(false, result["ok"])
        assertEquals("测试通知需要 Android 8.0 及以上；当前系统无法保证 60 秒自动清除。Root 检测仍可使用。", result["message"])
    }

    @Test fun rootTestRejectsUnsupportedSdkBeforeAccessingContextOrShell() {
        val result = IslandEngine.root(ContextWrapper(null), true)
        assertEquals(false, result["ok"])
        assertEquals("测试通知需要 Android 8.0 及以上；当前系统无法保证 60 秒自动清除。Root 检测仍可使用。", result["message"])
    }
}
