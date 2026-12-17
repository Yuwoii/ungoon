package ch.phish.ungoon.core.squads

import ch.phish.ungoon.core.TS
import ch.phish.ungoon.core.day
import ch.phish.ungoon.core.hours
import ch.phish.ungoon.core.rules.LocalDay
import java.time.ZoneId
import java.util.UUID

/** Twin of Swift's `SQ` in `SquadRulesTests`. */
object SQ {
    val zurich: ZoneId = ZoneId.of(TS.ZURICH)

    /** Monday of the week of [TS.now] and its neighbours. */
    val thisWeek = day(2026, 11, 30)
    val lastWeek = day(2026, 11, 23)
    val twoWeeksAgo = day(2026, 11, 16)

    fun id(number: Int): UUID =
        UUID.fromString("%02x000000-0000-4000-8000-0000000000%02x".format(number, number))

    fun ids(vararg numbers: Int): Set<UUID> = numbers.mapTo(mutableSetOf(), ::id)

    fun member(
        number: Int,
        role: SquadRole = SquadRole.MEMBER,
        joinedWeek: LocalDay = twoWeeksAgo,
        hour: Int = 0,
    ) = SquadMember(id(number), role, TS.cal.start(joinedWeek) + hour.hours, joinedWeek)

    fun squad(count: Int, joinedWeek: LocalDay = twoWeeksAgo): List<SquadMember> = (1..count).map {
        member(it, if (it == 1) SquadRole.OWNER else SquadRole.MEMBER, joinedWeek, hour = it)
    }
}
