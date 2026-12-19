package app.chess

import android.app.Activity
import android.graphics.Color
import android.graphics.Typeface
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.view.Gravity
import android.view.ViewGroup
import android.view.WindowManager
import android.widget.Button
import android.widget.LinearLayout
import android.widget.TextView

class MainActivity : Activity(), GameClient.Listener {
    companion object {
        // Phone reaches the Mac's server over USB: adb reverse tcp:8080 tcp:8080
        const val SERVER_URL = "ws://127.0.0.1:8080"
    }

    private lateinit var client: GameClient
    private lateinit var board: BoardView
    private lateinit var status: TextView
    private lateinit var topLabel: TextView
    private lateinit var topClock: TextView
    private lateinit var bottomLabel: TextView
    private lateinit var bottomClock: TextView
    private lateinit var action: Button

    private val ui = Handler(Looper.getMainLooper())
    private var state: GameState? = null
    private var stateAt = 0L
    private var inGame = false
    private var searching = false
    private var pendingFind = false

    private fun dp(v: Int) = (v * resources.displayMetrics.density).toInt()

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)

        // Screen protection: blocks screenshots, recording, casting and AI screen readers.
        window.setFlags(WindowManager.LayoutParams.FLAG_SECURE, WindowManager.LayoutParams.FLAG_SECURE)
        if (Build.VERSION.SDK_INT >= 31) {
            try { window.setHideOverlayWindows(true) } catch (_: Exception) { }
        }

        client = GameClient(SERVER_URL, this)
        buildUi()
        client.connect()
        tick()
    }

    private fun label(size: Float, bold: Boolean = false, color: Int = Color.parseColor("#222222")) =
        TextView(this).apply {
            textSize = size
            setTextColor(color)
            if (bold) typeface = Typeface.DEFAULT_BOLD
        }

    private fun row(left: TextView, right: TextView) = LinearLayout(this).apply {
        orientation = LinearLayout.HORIZONTAL
        setPadding(0, dp(8), 0, dp(8))
        addView(left, LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f))
        addView(right)
    }

    private fun buildUi() {
        val root = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setBackgroundColor(Color.parseColor("#F4F4F2"))
            setPadding(dp(16), dp(12), dp(16), dp(16))
            fitsSystemWindows = true
        }
        root.addView(label(11f, true, Color.parseColor("#B45309")).apply {
            text = "PRACTICE MODE · NO REAL MONEY"
            letterSpacing = 0.1f
        })

        topLabel = label(15f, true)
        topClock = label(20f, true).apply { typeface = Typeface.MONOSPACE }
        root.addView(row(topLabel, topClock))

        board = BoardView(this).apply { onMove = { from, to -> client.send("move", "from" to from, "to" to to) } }
        root.addView(board, LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT))

        bottomLabel = label(15f, true)
        bottomClock = label(20f, true).apply { typeface = Typeface.MONOSPACE }
        root.addView(row(bottomLabel, bottomClock))

        status = label(16f).apply {
            gravity = Gravity.CENTER
            setPadding(0, dp(12), 0, dp(12))
            text = "Connecting…"
        }
        root.addView(status, LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT))

        action = Button(this).apply {
            text = "Find game"
            setOnClickListener { onAction() }
        }
        root.addView(action, LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT))

        setContentView(root)
        showIdle()
    }

    private fun onAction() {
        if (inGame) {
            client.send("resign")
            return
        }
        searching = true
        action.isEnabled = false
        status.text = "Looking for an opponent…"
        if (client.connected) client.send("find") else {
            pendingFind = true
            client.connect()
        }
    }

    private fun showIdle() {
        action.text = "Find game"
        action.isEnabled = true
        topLabel.text = ""
        bottomLabel.text = ""
        topClock.text = ""
        bottomClock.text = ""
    }

    // --- GameClient.Listener ---

    override fun onConnected() {
        if (!inGame && !searching) status.text = "Connected. Tap Find game."
        if (pendingFind) {
            pendingFind = false
            client.send("find")
        }
    }

    override fun onQueued() {
        status.text = "Looking for an opponent…"
    }

    override fun onState(state: GameState) {
        this.state = state
        stateAt = SystemClock.elapsedRealtime()
        searching = false
        inGame = !state.over
        board.setState(state)

        val youWhite = state.you == "w"
        bottomLabel.text = if (youWhite) "You (White)" else "You (Black)"
        topLabel.text = if (state.opponent == "bot") "Practice bot" else "Opponent"

        if (state.over) {
            val won = (state.result == "1-0" && youWhite) || (state.result == "0-1" && !youWhite)
            val text = when {
                state.result == "1/2-1/2" -> "Draw"
                won -> "You won"
                else -> "You lost"
            }
            status.text = "$text · ${state.reason ?: ""}"
            action.text = "Find game"
            action.isEnabled = true
        } else {
            status.text = if (state.turn == state.you) "Your move" else "Opponent's move"
            action.text = "Resign"
            action.isEnabled = true
        }
        renderClocks()
    }

    override fun onError(message: String) {
        status.text = message.replaceFirstChar { it.uppercase() }
    }

    override fun onClosed(reason: String) {
        searching = false
        pendingFind = false
        status.text = if (inGame) "$reason. Your clock is still running." else reason
        if (!inGame) showIdle()
    }

    // --- clocks ---

    private fun fmt(ms: Long): String {
        val s = (ms.coerceAtLeast(0) + 999) / 1000
        return "%d:%02d".format(s / 60, s % 60)
    }

    private fun renderClocks() {
        val s = state ?: return
        val elapsed = if (s.over) 0L else SystemClock.elapsedRealtime() - stateAt
        val w = s.wMs - if (s.turn == "w") elapsed else 0L
        val b = s.bMs - if (s.turn == "b") elapsed else 0L
        val youWhite = s.you == "w"
        bottomClock.text = fmt(if (youWhite) w else b)
        topClock.text = fmt(if (youWhite) b else w)
    }

    private fun tick() {
        renderClocks()
        ui.postDelayed({ tick() }, 200)
    }

    // --- anti-cheat signal: leaving the app mid-game is logged by the server ---

    override fun onStop() {
        super.onStop()
        if (inGame) client.send("app_left")
    }

    override fun onDestroy() {
        ui.removeCallbacksAndMessages(null)
        client.close()
        super.onDestroy()
    }
}
