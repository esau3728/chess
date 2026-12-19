package app.chess

import android.content.Context
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.view.MotionEvent
import android.view.View

/** Draws the board from the server's state and reports taps as moves. Holds no chess rules. */
class BoardView(context: Context) : View(context) {
    var onMove: ((from: String, to: String) -> Unit)? = null

    private val pieces = CharArray(64) { ' ' }
    private var flipped = false
    private var you = "w"
    private var turn = "w"
    private var moves: Map<String, List<String>> = emptyMap()
    private var lastFrom = -1
    private var lastTo = -1
    private var selected = -1
    private var targets: List<Int> = emptyList()

    private val light = Color.parseColor("#EEEED2")
    private val dark = Color.parseColor("#769656")
    private val fill = Paint(Paint.ANTI_ALIAS_FLAG).apply { textAlign = Paint.Align.CENTER }
    private val outline = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        textAlign = Paint.Align.CENTER
        style = Paint.Style.STROKE
    }
    private val square = Paint()
    private val dot = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = Color.argb(110, 20, 20, 20) }

    // Text variation selector keeps the pawn from turning into an emoji.
    private fun glyph(p: Char): String {
        val g = when (p.lowercaseChar()) {
            'k' -> "\u265A"
            'q' -> "\u265B"
            'r' -> "\u265C"
            'b' -> "\u265D"
            'n' -> "\u265E"
            else -> "\u265F"
        }
        return g + "\uFE0E"
    }

    fun setState(s: GameState) {
        val rows = s.fen.substringBefore(' ').split('/')
        pieces.fill(' ')
        for ((i, row) in rows.withIndex()) {
            val rank = 7 - i
            var file = 0
            for (ch in row) {
                if (ch.isDigit()) file += ch - '0' else {
                    pieces[rank * 8 + file] = ch
                    file++
                }
            }
        }
        flipped = s.you == "b"
        you = s.you
        turn = s.turn
        moves = if (s.over) emptyMap() else s.moves
        lastFrom = s.lastFrom?.let(::index) ?: -1
        lastTo = s.lastTo?.let(::index) ?: -1
        selected = -1
        targets = emptyList()
        invalidate()
    }

    private fun index(name: String) = (name[1] - '1') * 8 + (name[0] - 'a')
    private fun name(idx: Int) = "${'a' + idx % 8}${'1' + idx / 8}"

    override fun onMeasure(widthSpec: Int, heightSpec: Int) {
        val w = MeasureSpec.getSize(widthSpec)
        setMeasuredDimension(w, w)
    }

    override fun onDraw(canvas: Canvas) {
        val sq = width / 8f
        fill.textSize = sq * 0.82f
        outline.textSize = sq * 0.82f
        outline.strokeWidth = sq * 0.04f
        val metrics = fill.fontMetrics
        val baseline = -(metrics.ascent + metrics.descent) / 2f

        for (row in 0 until 8) {
            for (col in 0 until 8) {
                val file = if (flipped) 7 - col else col
                val rank = if (flipped) row else 7 - row
                val idx = rank * 8 + file
                square.color = if ((file + rank) % 2 == 0) dark else light
                val left = col * sq
                val top = row * sq
                canvas.drawRect(left, top, left + sq, top + sq, square)
                if (idx == lastFrom || idx == lastTo) {
                    square.color = Color.argb(90, 255, 220, 0)
                    canvas.drawRect(left, top, left + sq, top + sq, square)
                }
                if (idx == selected) {
                    square.color = Color.argb(120, 40, 120, 255)
                    canvas.drawRect(left, top, left + sq, top + sq, square)
                }
                val p = pieces[idx]
                val cx = left + sq / 2
                val cy = top + sq / 2 + baseline
                if (p != ' ') {
                    val white = p.isUpperCase()
                    fill.color = if (white) Color.WHITE else Color.parseColor("#1E1E1E")
                    outline.color = Color.parseColor("#1E1E1E")
                    canvas.drawText(glyph(p), cx, cy, outline)
                    canvas.drawText(glyph(p), cx, cy, fill)
                }
                if (idx in targets) {
                    canvas.drawCircle(left + sq / 2, top + sq / 2, if (p == ' ') sq * 0.16f else sq * 0.42f, dot)
                }
            }
        }
    }

    override fun onTouchEvent(e: MotionEvent): Boolean {
        if (e.action == MotionEvent.ACTION_DOWN) return true
        if (e.action != MotionEvent.ACTION_UP) return false
        val sq = width / 8f
        val col = (e.x / sq).toInt().coerceIn(0, 7)
        val row = (e.y / sq).toInt().coerceIn(0, 7)
        val file = if (flipped) 7 - col else col
        val rank = if (flipped) row else 7 - row
        tap(rank * 8 + file)
        performClick()
        return true
    }

    private fun tap(idx: Int) {
        if (selected >= 0 && idx in targets) {
            val from = name(selected)
            selected = -1
            targets = emptyList()
            invalidate()
            onMove?.invoke(from, name(idx))
            return
        }
        val list = moves[name(idx)]
        if (turn == you && list != null) {
            selected = idx
            targets = list.map(::index)
        } else {
            selected = -1
            targets = emptyList()
        }
        invalidate()
    }
}
