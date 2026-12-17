package ch.phish.ungoon.core.rules

/**
 * What a rule answers when it can refuse. Swift throws a typed error here; Kotlin returns it, so the compiler reminds
 * the caller that "no" is a normal answer.
 */
sealed interface Outcome<out T, out E> {
    data class Success<out T>(val value: T) : Outcome<T, Nothing>

    data class Refused<out E>(val error: E) : Outcome<Nothing, E>

    val valueOrNull: T? get() = (this as? Success)?.value

    val errorOrNull: E? get() = (this as? Refused)?.error

    companion object {
        /** A check that passed and has nothing to hand back. */
        val ok: Outcome<Unit, Nothing> = Success(Unit)
    }
}

/** The value, or leave through [onRefused] (`return`, `throw` or a default). */
inline fun <T, E> Outcome<T, E>.getOrElse(onRefused: (E) -> T): T = when (this) {
    is Outcome.Success -> value
    is Outcome.Refused -> onRefused(error)
}

inline fun <T, R, E> Outcome<T, E>.map(transform: (T) -> R): Outcome<R, E> = when (this) {
    is Outcome.Success -> Outcome.Success(transform(value))
    is Outcome.Refused -> this
}

typealias RuleOutcome<T> = Outcome<T, RuleError>

/** An action whose [state] has to be stored even when the answer is no. */
data class Attempt<out S, out T>(val state: S, val outcome: RuleOutcome<T>)
