package ch.phish.ungoon.app

import android.app.Application
import android.app.NotificationManager
import androidx.test.core.app.ApplicationProvider
import androidx.work.Configuration
import androidx.work.WorkInfo
import androidx.work.WorkManager
import androidx.work.testing.WorkManagerTestInitHelper
import org.junit.Assert.assertEquals
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import java.time.Duration
import java.util.concurrent.TimeUnit

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [36], application = Application::class)
class AppPhoneTest {
    private val context = ApplicationProvider.getApplicationContext<Application>()
    private val notices = Notices(context)
    private val phone = AppPhone(context, Alarms(context), CheckInJobs(context), notices, NoPush)

    private val shown get() = context.getSystemService(NotificationManager::class.java).activeNotifications.size

    @Test fun planningRemindersLeavesTheShownOne() {
        Channel.createAll(context)
        notices.checkInReminder()
        phone.planCheckInReminders(listOf(Duration.ofHours(2)))
        assertEquals(1, shown)
        phone.clearCheckInReminder()
        assertEquals(0, shown)
    }

    @Test fun theSecondLookIsAJobOfItsOwn() {
        WorkManagerTestInitHelper.initializeTestWorkManager(context, Configuration.Builder().build())
        phone.planSecondLook(Duration.ofSeconds(60))
        val job = WorkManager.getInstance(context).getWorkInfosForUniqueWork("second-look").get(5, TimeUnit.SECONDS).single()
        assertEquals(WorkInfo.State.ENQUEUED, job.state)
        assertEquals(60_000L, job.initialDelayMillis)
    }
}
