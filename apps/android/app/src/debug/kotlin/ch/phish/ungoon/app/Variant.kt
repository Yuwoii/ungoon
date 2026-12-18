package ch.phish.ungoon.app

import android.app.Activity
import android.content.Context
import android.os.Bundle
import android.os.Process
import ch.phish.ungoon.blocking.Blocking
import ch.phish.ungoon.data.account.Account
import ch.phish.ungoon.data.account.SignInMethod
import ch.phish.ungoon.data.fake.FakeAccountService
import ch.phish.ungoon.data.fake.FakePartnerService
import ch.phish.ungoon.data.fake.FakeSquadService
import ch.phish.ungoon.data.state.FirstRunIntent
import kotlinx.coroutines.launch
import kotlin.system.exitProcess

/** Debug builds: a pretend server, so the app can be tried without one. Blocking stays the real one. */
internal fun variantClients(graph: AppGraph): Clients? {
    if (!ClientChoice(graph.app).isFake) return null
    return Clients(
        FakePartnerService(), FakeAccountService(Account("Sam", SignInMethod.GOOGLE, needsName = false)), FakeSquadService(),
        Blocking.adapter(graph.app),
    )
}

internal class ClientChoice(context: Context) {
    private val notes = context.getSharedPreferences("debug", Context.MODE_PRIVATE)
    var isFake: Boolean
        get() = notes.getBoolean("fake", false)
        // Written at once: the process ends right after.
        set(value) = check(notes.edit().putBoolean("fake", value).commit())
}

/** Switches what it was told and ends the process; the next start has the other clients. */
class ClientsActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        intent.getStringExtra("clients")?.let { ClientChoice(this).isFake = it == "fake" }
        val skipsFirstRun = intent.getStringExtra("firstrun") == "done"
        val core = graph.core
        finishAndRemoveTask()
        core.services.scope.launch {
            if (skipsFirstRun) {
                core.device.load()
                core.lifecycle.finishOnboarding(FirstRunIntent.SKIPPED)
            }
            Process.killProcess(Process.myPid())
            exitProcess(0)
        }
    }
}
