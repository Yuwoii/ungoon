package ch.phish.ungoon.features.partner

import android.content.Context
import android.text.format.DateUtils
import ch.phish.ungoon.R
import ch.phish.ungoon.app.format
import ch.phish.ungoon.app.title
import ch.phish.ungoon.core.rules.Level
import ch.phish.ungoon.core.rules.ModuleSlot
import ch.phish.ungoon.core.rules.UnlockPresetReason
import ch.phish.ungoon.core.rules.WeakeningReason
import ch.phish.ungoon.data.partner.PartnerError
import ch.phish.ungoon.data.partner.PartnerRequest
import ch.phish.ungoon.data.partner.PartnerRequestDetail
import java.time.Duration
import java.time.Instant

// Words of the partner screens. Only names, module kinds, levels, counts and times (PA-4, PR-1): never an app, a site,
// a Custom label of a friend or a typed reason. A friend's Custom module is "Custom 1".

/** "14:02". */
internal fun Context.time(at: Instant): String = format(at, "jm")

/** "Fri 19 Dec, 14:02". */
internal fun Context.dayTime(at: Instant): String = format(at, "EEEdMMMjm")

/** "1 Dec". */
internal fun Context.day(at: Instant): String = format(at, "dMMM")

/**
 * "2 hours ago", inside a sentence ("Last check-in 2 hours ago"): the phone's own words for it. DateUtils writes
 * them sentence-initial ("Vor 2 Stunden"), so the first letter is lowered. Only within a week: beyond that DateUtils
 * gives a date ("Dec 1"), whose month name keeps its capital.
 */
internal fun Context.ago(at: Instant, now: Instant): String {
    val text = DateUtils.getRelativeTimeSpanString(at.toEpochMilli(), now.toEpochMilli(), DateUtils.MINUTE_IN_MILLIS).toString()
    val isRelative = Duration.between(at, now).abs() < Duration.ofDays(7)
    val locale = resources.configuration.locales[0]
    return if (isRelative) text.replaceFirstChar { it.lowercase(locale) } else text
}

/** map-ios 4.5: "offline" only when there is no connection; everything else is "try again", never a code. */
internal fun Context.partnerErrorText(error: PartnerError): String = when (error) {
    PartnerError.Offline -> getString(R.string.common_youre_offline_partner_features_need_a_connection)
    is PartnerError.RateLimited -> getString(R.string.common_too_many_tries_try_again_at, time(error.retryAt))
    PartnerError.InvalidCode -> getString(R.string.common_that_code_doesnt_work_ask_for_a)
    PartnerError.OwnInvite -> getString(R.string.common_thats_your_own_invite_send_it_to)
    is PartnerError.AlreadyPaired -> getString(R.string.common_already_has_a_partner_they_can_unpair, error.name)
    PartnerError.PartnerCap -> getString(R.string.common_youre_already_partner_for_5_people_the)
    PartnerError.RequestClosed -> getString(R.string.common_this_was_already_answered_withdrawn_or_expired)
    PartnerError.NotSignedIn -> getString(R.string.common_sign_in_to_pair_first)
    PartnerError.AlreadyMutual -> getString(R.string.common_you_already_look_out_for_each_other)
    PartnerError.OwnPartnerExists -> getString(R.string.common_you_already_have_a_partner_unpair_first)
    PartnerError.NameNotAllowed -> getString(R.string.common_that_name_cant_be_used_pick_another)
    PartnerError.Server, PartnerError.NotFound -> getString(R.string.common_that_didnt_work_try_again_in_a)
}

/** A friend's module as they may show it: "Gaming", "Custom 1"; "a module" when they share no kind (PA-8). */
internal fun Context.friendModule(slot: ModuleSlot?): String =
    slot?.let { getString(it.title) } ?: getString(R.string.common_a_module)

/** My own module on my own screens: its label too. Screens that call this use `PrivateScreen()`. */
internal fun Context.ownModule(slot: ModuleSlot, label: String?): String =
    label?.takeIf { it.isNotBlank() } ?: getString(slot.title)

internal fun Context.levelName(level: Level): String = getString(level.title)

internal fun Context.reasonName(reason: UnlockPresetReason): String = getString(
    when (reason) {
        UnlockPresetReason.WORK -> R.string.common_work
        UnlockPresetReason.TALKING_TO_SOMEONE -> R.string.common_talking_to_someone
        UnlockPresetReason.OTHER -> R.string.common_other
    },
)

/** P6: what the friend asks to change. The kind of change only, never its target. */
internal fun Context.askedChange(change: WeakeningReason): String = getString(
    when (change) {
        WeakeningReason.LOWER_LEVEL -> R.string.partner_lower_the_level
        WeakeningReason.DISABLE_MODULE -> R.string.partner_switch_the_module_off
        WeakeningReason.DELETE_MODULE -> R.string.partner_delete_the_module
        WeakeningReason.REMOVE_TARGETS -> R.string.partner_remove_blocked_items
        WeakeningReason.RAISE_ALLOWANCE -> R.string.partner_raise_the_daily_allowance
        WeakeningReason.RAISE_OPEN_CAP -> R.string.partner_allow_more_opens_per_day
        WeakeningReason.NARROW_SCHEDULE -> R.string.partner_shorten_the_blocking_schedule
        WeakeningReason.SHORTEN_PAUSE -> R.string.partner_shorten_the_pause_before_opening
        WeakeningReason.SHORTEN_COOLDOWN -> R.string.partner_shorten_the_cooldown
        WeakeningReason.WEB_FILTER_OFF -> R.string.partner_switch_the_web_filter_off
        WeakeningReason.REMOVE_CUSTOM_DOMAIN -> R.string.partner_remove_a_blocked_website
    },
)

/** P7: what the friend changed. */
internal fun Context.madeChange(change: WeakeningReason): String = getString(
    when (change) {
        WeakeningReason.LOWER_LEVEL -> R.string.partner_lowered_the_level
        WeakeningReason.DISABLE_MODULE -> R.string.partner_switched_the_module_off
        WeakeningReason.DELETE_MODULE -> R.string.partner_deleted_the_module
        WeakeningReason.REMOVE_TARGETS -> R.string.partner_removed_blocked_items
        WeakeningReason.RAISE_ALLOWANCE -> R.string.partner_raised_the_daily_allowance
        WeakeningReason.RAISE_OPEN_CAP -> R.string.partner_allowed_more_opens_per_day
        WeakeningReason.NARROW_SCHEDULE -> R.string.partner_shortened_the_blocking_schedule
        WeakeningReason.SHORTEN_PAUSE -> R.string.partner_shortened_the_pause_before_opening
        WeakeningReason.SHORTEN_COOLDOWN -> R.string.partner_shortened_the_cooldown
        WeakeningReason.WEB_FILTER_OFF -> R.string.partner_switched_the_web_filter_off
        WeakeningReason.REMOVE_CUSTOM_DOMAIN -> R.string.partner_removed_a_blocked_website
    },
)

/** P5 and M1-Supporter: "Request: Gaming 15 min" / "Request: a module, 15 min". */
internal fun Context.requestLine(request: PartnerRequest): String {
    val slot = request.slot
    return when (val detail = request.detail) {
        is PartnerRequestDetail.Unlock -> if (slot == null) {
            getString(R.string.partner_request_a_module_min, detail.minutes.toString())
        } else {
            getString(R.string.partner_request_min, getString(slot.title), detail.minutes.toString())
        }
        is PartnerRequestDetail.Weakening -> if (slot == null) {
            getString(R.string.partner_request_make_a_module_less_strict)
        } else {
            getString(R.string.partner_request_make_less_strict, getString(slot.title))
        }
    }
}
