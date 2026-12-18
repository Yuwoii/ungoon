package ch.phish.ungoon.blocking.cover

import android.content.Context
import android.graphics.Color
import android.view.Gravity
import android.widget.Button
import android.widget.LinearLayout
import android.widget.TextView
import ch.phish.ungoon.blocking.R

/** For an `Application` without a `BlockScreenHost`: a missing host must never mean no cover. */
internal class PlainCover(context: Context, onClose: () -> Unit) : LinearLayout(context) {
    init {
        orientation = VERTICAL
        gravity = Gravity.CENTER
        setBackgroundColor(Color.BLACK)
        addView(
            TextView(context).apply {
                text = context.applicationInfo.loadLabel(context.packageManager)
                textSize = 24f
                setTextColor(Color.WHITE)
            },
            LayoutParams(LayoutParams.WRAP_CONTENT, LayoutParams.WRAP_CONTENT),
        )
        addView(
            Button(context).apply {
                setText(R.string.blocking_plain_close)
                setOnClickListener { onClose() }
            },
            LayoutParams(LayoutParams.WRAP_CONTENT, LayoutParams.WRAP_CONTENT),
        )
    }
}
