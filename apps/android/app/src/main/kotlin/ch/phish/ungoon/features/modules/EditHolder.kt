package ch.phish.ungoon.features.modules

import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.lifecycle.ViewModel
import ch.phish.ungoon.core.rules.Level
import ch.phish.ungoon.state.AppCore
import java.time.LocalDate

/**
 * What one module screen keeps while the phone turns or the window changes size. A view model of the screen's own
 * place in the back stack, so it lives in memory only: picked packages and a typed reason must never reach saved
 * state (AppCore), and a plain `remember` would lose them when the activity is made again.
 */
internal class EditHolder : ViewModel() {
    /** M7 drawn over the screen; holds the reason being typed and the timer that already runs. */
    var gate by mutableStateOf<GateModel?>(null)

    /** M4: the level tapped, before "Continue". Null = the module's own. */
    var level by mutableStateOf<Level?>(null)

    val picker = PickerState()
    val lock = LockChoice()

    fun open(core: AppCore, request: GateRequest) {
        gate = GateModel(core, request)
    }

    fun closeGate() {
        gate = null
    }
}

/** M3: what is ticked and searched while the screen is open. Null selection = what the module has stored. */
@Stable
internal class PickerState {
    var selected by mutableStateOf<Set<String>?>(null)
    var query by mutableStateOf("")
}

/** M6-Choose: the preset tapped (index) or the day picked. */
@Stable
internal class LockChoice {
    /** 30 days, as drawn. */
    var preset by mutableStateOf(DEFAULT_PRESET)
    var picked by mutableStateOf<LocalDate?>(null)

    private companion object {
        const val DEFAULT_PRESET = 2
    }
}
