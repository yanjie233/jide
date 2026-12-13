package top.yanjie233.jide.island

import org.junit.Assert.*
import org.junit.Test

class RootIdentityTest {
    @Test fun acceptsSuccessfulIdFromRootManager() {
        assertTrue(RootIdentity.isRoot(0, "uid=0(root) gid=0(root) groups=0(root) context=u:r:su:s0"))
    }

    @Test fun rejectsUnprivilegedUidAndCommandFailure() {
        assertFalse(RootIdentity.isRoot(0, "uid=10210(u0_a210) gid=10210(u0_a210)"))
        assertFalse(RootIdentity.isRoot(1, "uid=0(root)"))
        assertFalse(RootIdentity.isRoot(-1, ""))
    }

    @Test fun requiresACompleteUidToken() {
        assertTrue(RootIdentity.isRoot(0, "manager notice\nuid=0 gid=0"))
        assertFalse(RootIdentity.isRoot(0, "uid=01"))
        assertFalse(RootIdentity.isRoot(0, "notuid=0(root)"))
    }
}
