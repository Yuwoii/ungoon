package ch.phish.ungoon.blocking.cover

import android.content.Context
import android.os.Build
import android.view.KeyEvent
import android.view.MotionEvent
import android.view.View
import android.widget.FrameLayout
import android.window.OnBackInvokedCallback
import android.window.OnBackInvokedDispatcher
import androidx.annotation.RequiresApi

/** The outermost view of both covers: takes every touch and knows whether something lay over the last one. */
internal open class CoverRoot(context: Context, content: View) : FrameLayout(context) {
    /** The last finger came down through another app's window. */
    var isTouchObscured = false
        private set

    init {
        // Nothing may fall through to the app below.
        isClickable = true
        addView(content, LayoutParams(LayoutParams.MATCH_PARENT, LayoutParams.MATCH_PARENT))
    }

    override fun dispatchTouchEvent(event: MotionEvent): Boolean {
        if (event.actionMasked == MotionEvent.ACTION_DOWN) isTouchObscured = false
        // Not the "partially" flag: only a window over the finger itself can trick anyone.
        if (event.flags and MotionEvent.FLAG_WINDOW_IS_OBSCURED != 0) isTouchObscured = true
        return super.dispatchTouchEvent(event)
    }
}

/** A window without an activity has to look after the back button and the back gesture itself. */
internal class OverlayRoot(context: Context, content: View, private val onBack: () -> Unit) :
    CoverRoot(context, content) {
    private var backCallback: Any? = null

    override fun onAttachedToWindow() {
        super.onAttachedToWindow()
        if (Build.VERSION.SDK_INT >= 33) registerBack()
    }

    override fun onDetachedFromWindow() {
        if (Build.VERSION.SDK_INT >= 33) unregisterBack()
        super.onDetachedFromWindow()
    }

    /** Up to Android 12, and wherever the callback below is not in use. */
    override fun dispatchKeyEvent(event: KeyEvent): Boolean {
        if (event.keyCode != KeyEvent.KEYCODE_BACK) return super.dispatchKeyEvent(event)
        if (event.action == KeyEvent.ACTION_UP && !event.isCanceled) onBack()
        return true
    }

    @RequiresApi(33)
    private fun registerBack() {
        val callback = OnBackInvokedCallback { onBack() }
        findOnBackInvokedDispatcher()
            ?.registerOnBackInvokedCallback(OnBackInvokedDispatcher.PRIORITY_DEFAULT, callback)
        backCallback = callback
    }

    @RequiresApi(33)
    private fun unregisterBack() {
        (backCallback as? OnBackInvokedCallback)
            ?.let { findOnBackInvokedDispatcher()?.unregisterOnBackInvokedCallback(it) }
        backCallback = null
    }
}
