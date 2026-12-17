package ch.phish.ungoon.data

import ch.phish.ungoon.core.rules.Outcome

/**
 * Lets a chain of calls read top to bottom: the first refusal leaves [outcome] with its error. The same idea as Swift's
 * typed `throws`, kept inside this module.
 */
internal class OutcomeScope<E> {
    private val exit = Exit()
    private var error: Outcome.Refused<E>? = null

    fun refuse(error: E): Nothing {
        this.error = Outcome.Refused(error)
        throw exit
    }

    fun <T> Outcome<T, E>.orRefuse(): T = when (this) {
        is Outcome.Success -> value
        is Outcome.Refused -> refuse(error)
    }

    fun refusalFor(thrown: Exit): Outcome.Refused<E> = error?.takeIf { thrown === exit } ?: throw thrown

    /** No message and no stack trace: it never leaves [outcome]. */
    internal class Exit : RuntimeException(null, null, false, false)
}

internal inline fun <T, E> outcome(block: OutcomeScope<E>.() -> T): Outcome<T, E> {
    val scope = OutcomeScope<E>()
    return try {
        Outcome.Success(scope.block())
    } catch (thrown: OutcomeScope.Exit) {
        scope.refusalFor(thrown)
    }
}
