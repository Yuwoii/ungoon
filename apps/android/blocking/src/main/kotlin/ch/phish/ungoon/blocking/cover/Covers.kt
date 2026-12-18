package ch.phish.ungoon.blocking.cover

import android.app.Application
import android.content.Context
import android.content.Intent
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.platform.ComposeView
import androidx.compose.ui.platform.ViewCompositionStrategy
import ch.phish.ungoon.blocking.CoverPort
import ch.phish.ungoon.blocking.EngineLog
import ch.phish.ungoon.blocking.api.BlockScreenHost
import ch.phish.ungoon.blocking.api.BlockScreenHostOwner
import ch.phish.ungoon.blocking.api.BlockScreenRequest
import ch.phish.ungoon.blocking.api.BlockScreenTap
import ch.phish.ungoon.blocking.kind
import ch.phish.ungoon.core.blocking.visibility.CoverState
import java.lang.ref.WeakReference

/**
 * The two covers: an overlay window, which is fast and lies over split screens and small windows, and [BlockActivity],
 * which really pauses the app and cannot be hidden by the settings. Both draw [content] of the same [request].
 */
internal class Covers(
    private val app: Application,
    private val isPinned: () -> Boolean,
    private val launchIntent: (String) -> Intent?,
    onOwnScreen: () -> Unit,
) : CoverPort {
    private val main: Handler = Handler.createAsync(Looper.getMainLooper())
    private val overlay by lazy { OverlayWindow(app) }
    private val gate = TapGate()
    private var activity = WeakReference<BlockActivity>(null)
    private val screens = OwnScreens { front ->
        // Our button led to this screen: the overlay has done its work.
        if (front !is BlockActivity) removeOverlay("own_screen")
        onOwnScreen()
    }

    /** Called when "Close" was pressed, before the home screen comes. */
    var onClose: () -> Unit = {}

    /** [SmallWindowEnder] became the one small window that a phone shows. */
    var onSmallWindowsEnded: () -> Unit = {}

    @Volatile
    private var isOverlayShown = false

    /** What both covers show. Main thread. */
    var request: BlockScreenRequest? by mutableStateOf(null)
        private set

    init {
        app.registerActivityLifecycleCallbacks(screens)
    }

    override val state: CoverState get() = screens.coverState(isOverlayShown)
    override val isBlockActivityUp: Boolean get() = screens.isBlockActivityUp

    // From the loop

    override fun show(request: BlockScreenRequest, isAfresh: Boolean) = onMain {
        gate.reset()
        this.request = request
        main.removeCallbacks(closeFallback)
        if (!isOverlayShown) {
            isOverlayShown = overlay.cover { content(it) }
            EngineLog.write { "ev=overlay_add ok=$isOverlayShown" }
        }
        startBlockActivity(isAfresh)
    }

    override fun retryActivity(request: BlockScreenRequest, isAfresh: Boolean) = onMain {
        this.request = request.copy(needsWayOut = this.request?.needsWayOut == true && isPinned())
        startBlockActivity(isAfresh)
    }

    override fun offerWayOut(request: BlockScreenRequest) = onMain { this.request = request }

    override fun takeDown(closeActivity: Boolean) = onMain {
        removeOverlay("loop")
        if (closeActivity) activity.get()?.leave()
    }

    override fun endSmallWindow() = onMain { start(SmallWindowEnder.intent(app)) }

    override fun reopen(pkg: String) = onMain {
        launchIntent(pkg)?.let { start(it.addFlags(Intent.FLAG_ACTIVITY_NO_ANIMATION)) }
    }

    /** The service ends: nobody would take the overlay down any more. */
    fun serviceEnded() = onMain { removeOverlay("service_end") }

    // From the two windows

    fun attached(blockActivity: BlockActivity) {
        activity = WeakReference(blockActivity)
    }

    fun content(context: Context): CoverRoot {
        lateinit var root: CoverRoot
        val onTap = { tap: BlockScreenTap -> tapped(tap, root.isTouchObscured) }
        val host = host
        val view = if (host == null) {
            PlainCover(context) { closeTapped() }
        } else {
            ComposeView(context).apply {
                setViewCompositionStrategy(ViewCompositionStrategy.DisposeOnDetachedFromWindow)
                setContent { request?.let { host.BlockScreen(it, onTap) } }
            }
        }
        root = if (context is BlockActivity) CoverRoot(context, view) else OverlayRoot(context, view, ::closeTapped)
        return root
    }

    /** Back, on either of them. */
    fun closeTapped() {
        val app = request?.app
        if (app == null) goHome() else tapped(BlockScreenTap.Close(app.slot, app.pkg), isObscured = false)
    }

    private fun tapped(tap: BlockScreenTap, isObscured: Boolean) {
        if (!gate.lets(tap, isObscured, SystemClock.elapsedRealtime())) return
        EngineLog.write { "ev=tap $tap" }
        val next = answer(tap)
        if (next == null || tap is BlockScreenTap.Close || !start(next)) goHome()
        // Otherwise the overlay stays until that screen is in front, or the fallback ends it.
        main.postDelayed(closeFallback, FALLBACK_MS)
    }

    private fun answer(tap: BlockScreenTap): Intent? = try {
        host?.onTap(tap)?.takeIf(::isOurs)?.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
    } catch (e: RuntimeException) {
        // A fault in the app's own code must not keep anyone behind the cover.
        EngineLog.write { "ev=tap_failed kind=${e.kind}" }
        null
    }

    /** Only a screen of this app, by its full name: never something that another app could answer. */
    private fun isOurs(intent: Intent) = intent.component?.packageName == app.packageName

    private fun goHome() {
        onClose()
        start(Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_HOME).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        // With our activity below, nothing can shine through. Without it the overlay waits for the home screen, or the
        // app would flash up in between; the loop looks often now.
        if (screens.isCovering) removeOverlay("close") else main.postDelayed(closeFallback, FALLBACK_MS)
    }

    /**
     * Whatever went wrong, nobody stays locked in: the overlay goes a moment after a button was pressed. If the app is
     * still there, the loop covers it again. Not while an app is pinned: there the only way out is to unpin, which the
     * cover explains, and the buttons for that lie above it.
     */
    private val closeFallback = Runnable { if (!isPinned()) removeOverlay("fallback") }

    private fun removeOverlay(why: String) {
        main.removeCallbacks(closeFallback)
        if (!isOverlayShown) return
        overlay.remove()
        isOverlayShown = false
        EngineLog.write { "ev=overlay_remove why=$why" }
    }

    private fun startBlockActivity(isAfresh: Boolean) {
        EngineLog.write { "ev=activity_start afresh=$isAfresh" }
        start(BlockActivity.intent(app, isAfresh))
    }

    /** True does **not** mean that it opened: a refusal is silent. */
    private fun start(intent: Intent): Boolean = try {
        app.startActivity(intent)
        true
    } catch (e: RuntimeException) {
        EngineLog.write { "ev=start_failed kind=${e.kind}" }
        false
    }

    private val host: BlockScreenHost? get() = (app as? BlockScreenHostOwner)?.blockScreenHost

    private fun onMain(block: () -> Unit) {
        main.post(block)
    }

    private companion object {
        const val FALLBACK_MS = 1_500L
    }
}
