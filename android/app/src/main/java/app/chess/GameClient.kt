package app.chess

import android.os.Handler
import android.os.Looper
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.Response
import okhttp3.WebSocket
import okhttp3.WebSocketListener
import org.json.JSONObject
import java.util.concurrent.TimeUnit

data class GameState(
    val you: String,
    val opponent: String,
    val fen: String,
    val turn: String,
    val wMs: Long,
    val bMs: Long,
    val moves: Map<String, List<String>>,
    val lastFrom: String?,
    val lastTo: String?,
    val over: Boolean,
    val result: String?,
    val reason: String?,
) {
    companion object {
        fun parse(o: JSONObject): GameState {
            val moves = HashMap<String, List<String>>()
            val mo = o.optJSONObject("moves")
            if (mo != null) {
                for (k in mo.keys()) {
                    val arr = mo.getJSONArray(k)
                    moves[k] = List(arr.length()) { arr.getString(it) }
                }
            }
            val last = o.optJSONObject("lastMove")
            val clocks = o.getJSONObject("clocks")
            return GameState(
                you = o.getString("you"),
                opponent = o.getString("opponent"),
                fen = o.getString("fen"),
                turn = o.getString("turn"),
                wMs = clocks.getLong("w"),
                bMs = clocks.getLong("b"),
                moves = moves,
                lastFrom = last?.getString("from"),
                lastTo = last?.getString("to"),
                over = o.getBoolean("over"),
                result = if (o.isNull("result")) null else o.getString("result"),
                reason = if (o.isNull("reason")) null else o.getString("reason"),
            )
        }
    }
}

/** WebSocket link to the game server. All callbacks run on the main thread. */
class GameClient(private val url: String, private val listener: Listener) {
    interface Listener {
        fun onConnected()
        fun onQueued()
        fun onState(state: GameState)
        fun onError(message: String)
        fun onClosed(reason: String)
    }

    private val http = OkHttpClient.Builder()
        .pingInterval(20, TimeUnit.SECONDS)
        .connectTimeout(5, TimeUnit.SECONDS)
        .build()
    private val main = Handler(Looper.getMainLooper())
    private var ws: WebSocket? = null

    @Volatile
    var connected = false
        private set

    fun connect() {
        if (ws != null) return
        ws = http.newWebSocket(Request.Builder().url(url).build(), object : WebSocketListener() {
            override fun onOpen(webSocket: WebSocket, response: Response) {
                connected = true
                main.post { listener.onConnected() }
            }

            override fun onMessage(webSocket: WebSocket, text: String) {
                val o = try { JSONObject(text) } catch (e: Exception) { return }
                main.post {
                    when (o.optString("type")) {
                        "queued" -> listener.onQueued()
                        "state" -> listener.onState(GameState.parse(o))
                        "error" -> listener.onError(o.optString("message", "error"))
                    }
                }
            }

            override fun onClosed(webSocket: WebSocket, code: Int, reason: String) = lost("Connection closed")

            override fun onFailure(webSocket: WebSocket, t: Throwable, response: Response?) =
                lost("Cannot reach the game server")

            private fun lost(why: String) {
                connected = false
                ws = null
                main.post { listener.onClosed(why) }
            }
        })
    }

    fun send(type: String, vararg extra: Pair<String, String>) {
        val o = JSONObject().put("type", type)
        for ((k, v) in extra) o.put(k, v)
        ws?.send(o.toString())
    }

    fun close() {
        ws?.close(1000, null)
        ws = null
        connected = false
    }
}
