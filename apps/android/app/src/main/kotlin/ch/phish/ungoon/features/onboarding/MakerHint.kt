package ch.phish.ungoon.features.onboarding

import androidx.annotation.StringRes
import ch.phish.ungoon.R
import java.util.Locale

/**
 * Makers whose own battery saver stops apps beyond what Android does (a2-background-oem.md section 5). Only makers
 * with a text of ours: Samsung's "never sleeping apps", the autostart switch of Xiaomi, Huawei, Honor, Oppo, OnePlus,
 * realme and vivo. Everyone else gets no hint rather than a guess.
 */
enum class MakerHint(@param:StringRes val text: Int) {
    AUTOSTART(R.string.android_battery_maker_autostart),
    NEVER_SLEEPING(R.string.android_battery_maker_sleeping),
    ;

    companion object {
        private val autostart = setOf("xiaomi", "redmi", "poco", "huawei", "honor", "oppo", "oneplus", "realme", "vivo")

        /** [manufacturer] as in `Build.MANUFACTURER`. */
        fun of(manufacturer: String): MakerHint? = when (manufacturer.trim().lowercase(Locale.ROOT)) {
            "samsung" -> NEVER_SLEEPING
            in autostart -> AUTOSTART
            else -> null
        }
    }
}
