package ch.phish.ungoon.blocking

import android.os.SystemClock
import android.util.Log

/**
 * Off unless someone with a cable asks for it (`setprop log.tag.LoggoutBlock DEBUG`), in release and debug builds
 * alike; the emulator suite reads it. Only fixed words, numbers and class names of exceptions go in: no package name,
 * no label, no exception message (the system puts package names into those).
 */
internal object EngineLog {
    private const val TAG = "LoggoutBlock"

    inline fun write(text: () -> String) {
        if (isOn()) line(text())
    }

    fun isOn(): Boolean = Log.isLoggable(TAG, Log.DEBUG)

    fun line(text: String) {
        Log.d(TAG, "t=${SystemClock.elapsedRealtime()} $text")
    }
}

/** For the log: the kind of failure, never its message. */
internal val Throwable.kind: String get() = javaClass.simpleName
