package ch.phish.ungoon.features.settings

import ch.phish.ungoon.blocking.api.BlockingPermissions
import ch.phish.ungoon.blocking.api.SettingsScreen
import ch.phish.ungoon.core.blocking.BlockingNotice
import ch.phish.ungoon.core.blocking.ProtectionStatus
import ch.phish.ungoon.core.privacy.OutboundPayloadKeys
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class SettingsLogicTest {
    @Test fun turnBackOnOpensTheFirstPermissionThatIsOff() {
        assertEquals(SettingsScreen.USAGE_ACCESS, BlockingPermissions(usageAccess = false, overlay = false).firstMissing())
        assertEquals(SettingsScreen.OVERLAY, BlockingPermissions(usageAccess = true, overlay = false).firstMissing())
        assertNull(BlockingPermissions(usageAccess = true, overlay = true).firstMissing())
        // Unknown is not "off": nothing to point at.
        assertNull(BlockingPermissions(usageAccess = null, overlay = null).firstMissing())
    }

    @Test fun theExactFieldsAreTheWholeAllowlistSorted() {
        val fields = exactFields()
        assertEquals(OutboundPayloadKeys.allowlist, fields.toSet())
        assertEquals(fields.sorted(), fields)
    }

    @Test fun everyStatusHasAWord() {
        for (status in ProtectionStatus.entries) assertTrue(status.look().second != 0)
    }

    @Test fun onlyHarmlessNoticesCountAsOk() {
        assertTrue(BlockingNotice.NONE.isQuiet)
        assertFalse(BlockingNotice.PAUSED.isQuiet)
        assertFalse(BlockingNotice.USAGE_ACCESS_OFF.isQuiet)
        assertFalse(BlockingNotice.CANNOT_SEE_APPS.isQuiet)
    }
}
