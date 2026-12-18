package ch.phish.ungoon.blockingtests

import android.app.Activity
import android.app.Application
import android.content.Intent
import android.graphics.Color.BLACK
import android.os.Bundle
import android.widget.TextView
import androidx.activity.ComponentActivity
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import ch.phish.ungoon.blocking.Blocking
import ch.phish.ungoon.blocking.api.BlockScreenHost
import ch.phish.ungoon.blocking.api.BlockScreenHostOwner
import ch.phish.ungoon.blocking.api.BlockScreenRequest
import ch.phish.ungoon.blocking.api.BlockScreenTap

/**
 * Only asks for the engine. Unlike the real app it does **not** apply a plan at the start, so whatever is blocked
 * after a restart was blocked by the engine alone.
 */
class TestApp : Application(), BlockScreenHostOwner {
    override val blockScreenHost: BlockScreenHost = TestBlockScreen(this)

    override fun onCreate() {
        super.onCreate()
        Blocking.adapter(this)
    }
}

/** Magenta, so a screenshot can tell it from the green victim. */
private class TestBlockScreen(private val app: Application) : BlockScreenHost {
    @Composable
    override fun BlockScreen(request: BlockScreenRequest, onTap: (BlockScreenTap) -> Unit) {
        val target = request.app
        Column(
            Modifier.fillMaxSize().background(Color(0xFFC800C8)),
            verticalArrangement = Arrangement.Center,
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            Line("BLOCKED ${target.slot} ${target.level}")
            if (request.needsWayOut) Line("UNPIN FIRST")
            Line("CLOSE") { onTap(BlockScreenTap.Close(target.slot, target.pkg)) }
            Line("SECOND") { onTap(BlockScreenTap.Second(target.slot, target.pkg)) }
            Line("HELP") { onTap(BlockScreenTap.GetHelp(target.slot, target.pkg)) }
        }
    }

    @Composable
    private fun Line(text: String, onClick: (() -> Unit)? = null) {
        val base = if (onClick == null) Modifier else Modifier.clickable(onClick = onClick)
        BasicText(text, base.padding(16.dp), style = TextStyle(Color.White, 24.sp))
    }

    override fun onTap(tap: BlockScreenTap): Intent? {
        taps += tap.toString()
        return if (tap is BlockScreenTap.Close) null else Intent(app, NextActivity::class.java)
    }

    companion object {
        val taps = mutableListOf<String>()
    }
}

internal val tapsSeen: List<String> get() = TestBlockScreen.taps

/** "The person opened our app." */
class MainActivity : Activity() {
    override fun onCreate(state: Bundle?) {
        super.onCreate(state)
        setContentView(TextView(this).apply { text = "TEST HOST"; setBackgroundColor(BLACK) })
    }
}

/** Where the second button leads. */
class NextActivity : ComponentActivity() {
    override fun onCreate(state: Bundle?) {
        super.onCreate(state)
        setContentView(TextView(this).apply { text = "NEXT SCREEN"; setBackgroundColor(BLACK) })
    }
}
