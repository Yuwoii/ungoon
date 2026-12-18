package ch.phish.ungoon.features.help

import ch.phish.ungoon.core.rules.Level
import ch.phish.ungoon.core.rules.ModuleSlot
import ch.phish.ungoon.core.rules.ShieldTopCard
import ch.phish.ungoon.core.rules.UnlockRequestPhase
import ch.phish.ungoon.state.AppCore
import java.time.Instant

/** What block 0 of X1 offers. Words come later ([HelpCardView]); this is the decision, so it can be tested. */
internal sealed interface HelpCard {
    val slot: ModuleSlot

    /** From a block screen: the card of the module that blocked (X1-Shield-*). */
    data class Shield(
        override val slot: ModuleSlot,
        val card: ShieldTopCard,
        /** X1-Shield-OpenToo: another app of the module is open; this one can open until the same time. */
        val openTooUntil: Instant?,
        /** A partner can be asked (Lockdown, or Commit / cap with a partner). */
        val canAsk: Boolean,
        /** A request for this module is out: "See your request". */
        val hasRequestOut: Boolean,
    ) : HelpCard

    /** From M7: how the level can be lowered ("X1 from M7, block 0"). */
    data class LowerLevel(override val slot: ModuleSlot, val path: Path) : HelpCard

    sealed interface Path {
        data class Locked(val until: Instant) : Path
        data class WaitOrAsk(val canAsk: Boolean) : Path
        data class Gate(val level: Level) : Path
    }

    companion object {
        /**
         * Null = no card (Home, Settings, a module page). A slot alone is a module page; the shield card needs a block
         * screen for that module in the last 10 min ([ch.phish.ungoon.state.Presenter.recentlyBlocked]), because an
         * old block says nothing about why help is wanted now.
         */
        fun of(core: AppCore, slot: ModuleSlot?, fromGate: Boolean): HelpCard? {
            slot ?: return null
            val now = core.device.now()
            val hasPartner = core.people.value.hasPartner
            val module = core.module(slot)
            if (fromGate) {
                module ?: return null
                val end = module.lockPeriod?.end
                val path = when {
                    module.hasActiveLockPeriod(now) && end != null -> Path.Locked(end)
                    module.level == Level.LOCKDOWN -> Path.WaitOrAsk(hasPartner)
                    else -> Path.Gate(module.level)
                }
                return LowerLevel(slot, path)
            }
            val blocked = core.presenter.recentlyBlocked(now)?.takeIf { it.slot == slot } ?: return null
            val card = core.opens.topCard(slot)
            val openToo = (card as? ShieldTopCard.Open)?.until?.let { core.opens.openTooUntil(slot, blocked.pkg) }
            val canAsk = hasPartner && module != null && when (card) {
                is ShieldTopCard.LockdownPaired, ShieldTopCard.CapReached -> true
                is ShieldTopCard.Commit -> card.allowanceRemainingMinutes <= 0
                else -> false
            }
            val phase = core.unlocks.request(slot)?.phase(now)
            return Shield(slot, card, openToo, canAsk, phase is UnlockRequestPhase.Waiting)
        }
    }
}
