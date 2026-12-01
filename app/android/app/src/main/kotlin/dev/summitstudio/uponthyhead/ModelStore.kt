package dev.summitstudio.uponthyhead

import android.content.Context
import android.net.ConnectivityManager
import android.net.Network
import android.net.NetworkCapabilities
import android.os.Handler
import android.os.Looper
import android.os.StatFs
import android.util.Log
import java.io.File
import java.io.FileOutputStream
import java.io.IOException
import java.net.HttpURLConnection
import java.net.URL
import java.security.MessageDigest

/**
 * The speech model, downloaded only after the person taps Download (docs/android-plan.md 3.5).
 *
 * What it is (name, address, size, SHA-256) is decided on the Dart side (lib/record/words_model.dart)
 * and handed over with each request. It is kept in the app's no-backup folder: private to the app,
 * never in Android's backup, out of reach of other apps. It is written to `<name>.part` and becomes
 * `<name>` only once its size and SHA-256 are right; a file that is wrong is deleted and refused.
 *
 * The download runs on its own thread while the app's process lives (no background service): leave
 * the app and it goes on; lose the connection and it waits for one, then carries on from the byte it
 * had (an HTTP range request; a server that will not resume starts it again from the beginning).
 * The app killed: the next launch carries on, because the person's Download is remembered until the
 * model is there or they remove it.
 */
class ModelStore internal constructor(
    private val platform: Platform,
    private val changed: (Map<String, Any?>) -> Unit,
    private val checkpoint: ((Checkpoint) -> Unit)? = null,
) {
    constructor(context: Context, changed: (Map<String, Any?>) -> Unit) :
        this(AndroidPlatform(context), changed)

    companion object {
        private const val TAG = "model"

        /** Room kept free beyond the model itself, so the phone is never filled to the brim. */
        const val MARGIN = 50L * 1024 * 1024

        /**
         * Answers in a row that end short without getting further than any before them. A server
         * that ignores Range and always stops at the same byte would otherwise be asked for ever.
         */
        const val STALLS = 5
    }

    data class Spec(val name: String, val url: String, val bytes: Long, val sha256: String)

    internal interface Platform {
        val dir: File
        fun wanted(): Spec?
        fun remember(spec: Spec)
        fun forget()
        fun freeBytes(): Long
        fun network(): Pair<Boolean, Boolean>
        fun post(action: () -> Unit)
        fun openConnection(url: String): HttpURLConnection
        fun waitForNetwork(ms: Long)
    }

    // The JVM tests pause a worker here while Cancel and Download run on another thread.
    internal enum class Checkpoint { RESPONSE_OWNED, WAITING_OWNED, FINISH_OWNED }

    private val dir = platform.dir

    @Volatile private var thread: Thread? = null

    /** The download's open connection, closed by Cancel so a read stuck on the network ends now
     *  rather than at its 20 s timeout, and nothing more is fetched for no one (PR #3). */
    @Volatile private var connection: HttpURLConnection? = null
    @Volatile private var state = "absent"
    @Volatile private var problem: String? = null
    @Volatile private var lastSent = 0L

    // Moved on by each new download and each Cancel, so a snapshot of the screens taken before
    // either is never shown after it (a worker can be stopped between taking and posting one).
    @Volatile private var generation = 0

    fun file(spec: Spec) = File(dir, spec.name)
    private fun part(spec: Spec) = File(dir, spec.name + ".part")

    /** The model, if it is on the phone whole (checked when it arrived). */
    fun ready(spec: Spec): File? = file(spec).takeIf { it.isFile && it.length() == spec.bytes }

    /** The Download the person tapped, remembered until the model is here or removed. */
    fun wanted(): Spec? = platform.wanted()

    private fun freeBytes(): Long = platform.freeBytes()

    private fun network(): Pair<Boolean, Boolean> = platform.network()

    /** Everything the screens need. */
    fun describe(spec: Spec): Map<String, Any?> {
        val (online, metered) = network()
        val s = when {
            ready(spec) != null -> "ready"
            thread != null -> state
            problem != null -> "failed"
            else -> "absent"
        }
        val have = if (s == "ready") spec.bytes else part(spec).let { if (it.exists()) it.length() else 0L }
        return mapOf(
            "state" to s, // absent, downloading, waiting (for a connection), checking, ready, failed
            "problem" to problem, // checksum, room, server, null
            "got" to have,
            "total" to spec.bytes,
            "size" to if (s == "ready") file(spec).length() else 0L,
            "free" to freeBytes(),
            "needed" to (spec.bytes - have + MARGIN),
            "online" to online,
            "metered" to metered,
            "wanted" to (wanted()?.url == spec.url),
        )
    }

    /**
     * [worker]: sent by the download's thread, which speaks only while it owns the download. One that
     * was replaced would otherwise post the new download's "downloading" after that one's "ready".
     */
    private fun send(spec: Spec, force: Boolean = false, worker: Boolean = false) {
        val now = System.currentTimeMillis()
        if (!force && now - lastSent < 250) return
        val g = synchronized(this) { if (worker && !ownsDownload()) return; generation }
        lastSent = now
        post(spec, g)
    }

    private fun post(spec: Spec, g: Int) {
        val d = describe(spec)
        platform.post { if (g == generation) changed(d) }
    }

    /** The person tapped Download (or the app opened again after they had). */
    @Synchronized
    fun download(spec: Spec) {
        if (ready(spec) != null) return send(spec, true)
        platform.remember(spec)
        if (thread != null) return send(spec, true)
        problem = null
        state = "downloading"
        generation++
        // published before it starts, so the thread's own check (fetch) never mistakes itself for a
        // replaced one
        val t = Thread({ run(spec) }, "model-download")
        thread = t
        t.start()
        send(spec, true)
    }

    /** Stop and forget the Download, removing what had come. */
    @Synchronized
    fun cancel(spec: Spec) {
        stop(spec)
        send(spec, true)
    }

    /** Settings: take the model off the phone. */
    @Synchronized
    fun remove(spec: Spec) {
        // Not cancel(): it would say "ready" while the model is still there, just before it goes.
        stop(spec)
        file(spec).delete()
        dir.listFiles()?.forEach { it.delete() }
        send(spec, true)
    }

    private fun stop(spec: Spec) {
        // Give up ownership before removing the piece. The worker may be waiting for this
        // lock or for the server, so waiting for it here would hold up Cancel.
        val worker = thread
        thread = null
        generation++
        worker?.interrupt()
        // an interrupt does not wake a thread blocked on a socket; closing it does
        connection?.let { runCatching { it.disconnect() } }
        connection = null
        platform.forget()
        part(spec).delete()
        problem = null
    }

    private fun ownsDownload() = thread === Thread.currentThread()

    private fun checkOwner() {
        if (!ownsDownload()) throw InterruptedException()
    }

    // A replaced worker may still be on its way out; only the owner says why the download stopped,
    // or a Remove would be followed by "could not be found" on the screen.
    private fun stopped(why: String) = synchronized(this) { if (ownsDownload()) problem = why }

    // Likewise for what the download is doing: a replaced worker must not say "waiting" over the
    // new download.
    private fun doing(what: String) = synchronized(this) { if (ownsDownload()) state = what }

    /** An answer that was being written to the piece and ended at [at] bytes, short of the model. */
    private class CutShort(val at: Long, m: String, cause: Throwable? = null) : IOException(m, cause)

    private fun run(spec: Spec) {
        var wait = 2000L
        var startedOver = false
        var furthest = -1L
        var stalls = 0
        try {
            while (ownsDownload()) {
                try {
                    if (fetch(spec, startedOver)) break
                    startedOver = true // fetch only asks to start over after a 416
                    // a new piece from byte 0: how far the old one got says nothing of this one
                    furthest = -1L
                    stalls = 0
                    wait = 2000L
                } catch (e: RoomException) {
                    stopped("room")
                    Log.w(TAG, "not enough room: ${e.message}")
                    break
                } catch (e: ChecksumException) {
                    stopped("checksum")
                    Log.w(TAG, "refused: ${e.message}")
                    break
                } catch (e: ServerException) {
                    stopped("server")
                    Log.w(TAG, "server: ${e.message}")
                    break
                } catch (e: IOException) {
                    if (!ownsDownload()) break
                    if (e is CutShort) {
                        // No answer before it got this far: the server's file ends here, or it will
                        // not resume and stops short each time. Unanswered tries (no connection) do
                        // not count.
                        if (e.at > furthest) {
                            furthest = e.at
                            stalls = 0
                        } else if (++stalls >= STALLS) {
                            stopped("server")
                            Log.w(TAG, "server: $STALLS answers in a row ended at or before byte $furthest")
                            break
                        }
                    }
                    checkpoint?.invoke(Checkpoint.WAITING_OWNED)
                    // lost the connection: wait for one, then carry on from where it stopped
                    Log.i(TAG, "interrupted at ${part(spec).length()} bytes: $e; waiting for a connection")
                    doing("waiting")
                    send(spec, true, worker = true)
                    platform.waitForNetwork(wait)
                    wait = (wait * 2).coerceAtMost(30_000)
                    doing("downloading")
                }
            }
        } catch (e: InterruptedException) {
            // cancelled
        } finally {
            var last: Int? = null
            if (ownsDownload()) {
                checkpoint?.invoke(Checkpoint.FINISH_OWNED)
                synchronized(this) {
                    // Cancel and Download can replace this worker while it is finishing. Only the
                    // owner says it has stopped (see send); Cancel has spoken for a replaced one.
                    if (ownsDownload()) {
                        thread = null
                        last = generation
                    }
                }
            }
            last?.let { post(spec, it) }
        }
    }

    private class RoomException(m: String) : Exception(m)
    private class ChecksumException(m: String) : Exception(m)
    private class ServerException(m: String) : Exception(m)

    /** One attempt. True when the model is in place. */
    private fun fetch(spec: Spec, startedOver: Boolean): Boolean {
        val part = part(spec)
        // Cancel and Download hold this same lock. Check again before each change to the piece,
        // since the server can keep this worker waiting while a new one takes over.
        var have = synchronized(this) {
            checkOwner()
            val length = part.length()
            if (length > spec.bytes) {
                part.delete()
                0L
            } else {
                length
            }
        }
        if (have < spec.bytes) {
            val needed = spec.bytes - have + MARGIN
            val free = freeBytes()
            if (free < needed) throw RoomException("$free free, $needed needed")
            val c = platform.openConnection(spec.url)
            connection = c
            c.connectTimeout = 15_000
            c.readTimeout = 20_000
            c.instanceFollowRedirects = true
            c.setRequestProperty("Accept-Encoding", "identity")
            // Android's own agent names the phone (model, version, build). This download may say the app's name only.
            c.setRequestProperty("User-Agent", "UponThyHead")
            if (have > 0) c.setRequestProperty("Range", "bytes=$have-")
            try {
                val code = c.responseCode
                Log.i(TAG, "GET ${c.url.host} → $code from byte $have")
                // A download cancelled while it waited for this answer, and since started again,
                // has a newer thread: this one must not touch the piece that one is writing.
                checkOwner()
                checkpoint?.invoke(Checkpoint.RESPONSE_OWNED)
                if (code == 416) {
                    // The range is past the end of what the server will send. The piece on
                    // disk is still short of the model, so it is not finished: throw it away
                    // and ask for the whole file, with no Range. A 416 on a request that
                    // asked for no range is the server refusing the file, and asking again
                    // would never end. Only once: a second 416 means the server's file is
                    // shorter than the model, and starting over again would download it
                    // again and again, as fast as the network allows.
                    synchronized(this) {
                        checkOwner()
                        if (have == 0L || startedOver || (!part.delete() && part.exists())) throw ServerException("HTTP 416")
                    }
                    return false
                }
                val append = when {
                    code == 206 && have > 0 -> true
                    // the server's file is not the model's size: nothing to gain by fetching it, and
                    // fetching it again and again would never end
                    code == 200 && c.contentLengthLong >= 0 && c.contentLengthLong != spec.bytes ->
                        throw ServerException("HTTP 200 of ${c.contentLengthLong} bytes, not ${spec.bytes}")
                    code == 200 -> { have = 0; false } // the server would not resume: start again
                    code in 500..599 -> throw IOException("server $code")
                    else -> throw ServerException("HTTP $code")
                }
                val output = synchronized(this) {
                    checkOwner()
                    FileOutputStream(part, append)
                }
                output.use { out ->
                    c.inputStream.use { inp ->
                        val buf = ByteArray(64 * 1024)
                        while (true) {
                            if (Thread.interrupted()) throw InterruptedException()
                            checkOwner()
                            // only a cut-off answer counts towards STALLS; a failed write is the phone's
                            val n = try {
                                inp.read(buf)
                            } catch (e: IOException) {
                                throw CutShort(have, "cut off at $have of ${spec.bytes}: $e", e)
                            }
                            if (n < 0) break
                            synchronized(this) {
                                checkOwner()
                                out.write(buf, 0, n)
                            }
                            have += n
                            if (have > spec.bytes) break
                            send(spec, worker = true)
                        }
                        // Not under the lock, so Download on the main thread need not wait: a flush
                        // changes no bytes, even on the new download's piece if Cancel could not remove
                        // it, and only the owner goes on to check and rename the piece.
                        out.fd.sync()
                    }
                }
                // A whole response with no length that ends cleanly is the server's file. A broken
                // connection throws during the read of a sized or chunked body, and a sized one that
                // ends short (the size was checked above) is resumed.
                if (code == 200 && c.contentLengthLong < 0 && have < spec.bytes) {
                    throw ServerException("HTTP 200 ended at $have of ${spec.bytes}")
                }
            } finally {
                if (connection === c) connection = null
                c.disconnect()
            }
            if (part.length() < spec.bytes) throw CutShort(part.length(), "ended at ${part.length()} of ${spec.bytes}")
        }
        doing("checking")
        send(spec, true, worker = true)
        val sha = sha256(part)
        // Under the lock download() and cancel() hold, so a cancel cannot come between the check and
        // the files: cancelled while checking, and started again, the piece is the new download's.
        synchronized(this) {
            checkOwner()
            if (part.length() != spec.bytes || !sha.equals(spec.sha256, ignoreCase = true)) {
                part.delete()
                platform.forget()
                throw ChecksumException("${part.length()} bytes, SHA-256 $sha; expected ${spec.bytes}, ${spec.sha256}")
            }
            if (!part.renameTo(file(spec))) throw IOException("could not put the model in place")
            platform.forget()
            state = "ready"
        }
        Log.i(TAG, "the model is here and checked (${spec.name}, ${spec.bytes} bytes)")
        return true
    }

    private fun sha256(f: File): String {
        val md = MessageDigest.getInstance("SHA-256")
        f.inputStream().use { i ->
            val buf = ByteArray(1 shl 16)
            while (true) {
                val n = i.read(buf)
                if (n < 0) break
                md.update(buf, 0, n)
            }
        }
        return md.digest().joinToString("") { "%02x".format(it) }
    }

    private class AndroidPlatform(private val context: Context) : Platform {
        override val dir = File(context.noBackupFilesDir, "models").also { it.mkdirs() }
        private val prefs = context.getSharedPreferences("model", Context.MODE_PRIVATE)
        private val main = Handler(Looper.getMainLooper())
        private val connectivity = context.getSystemService(ConnectivityManager::class.java)

        override fun wanted(): Spec? {
            val url = prefs.getString("url", null) ?: return null
            return Spec(prefs.getString("name", "")!!, url, prefs.getLong("bytes", 0), prefs.getString("sha256", "")!!)
        }

        override fun freeBytes(): Long {
            // tests, in a debuggable build only: pretend the phone has this much room
            val debuggable = context.applicationInfo.flags and android.content.pm.ApplicationInfo.FLAG_DEBUGGABLE != 0
            val fake = File(context.filesDir, "debug_free_bytes")
            if (debuggable && fake.exists()) fake.readText().trim().toLongOrNull()?.let { return it }
            return StatFs(dir.path).availableBytes
        }

        override fun network(): Pair<Boolean, Boolean> {
            val caps = connectivity.getNetworkCapabilities(connectivity.activeNetwork)
            val online = caps?.hasCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET) == true
            return online to connectivity.isActiveNetworkMetered
        }

        override fun remember(spec: Spec) {
            prefs.edit().putString("url", spec.url).putString("name", spec.name).putLong("bytes", spec.bytes)
                .putString("sha256", spec.sha256).apply()
        }

        override fun forget() {
            prefs.edit().clear().apply()
        }

        override fun post(action: () -> Unit) {
            main.post { action() }
        }

        override fun openConnection(url: String) = URL(url).openConnection() as HttpURLConnection

        /** Sleeps until a network with the internet is there (at most [ms], then tries anyway). */
        override fun waitForNetwork(ms: Long) {
            val lock = Object()
            val cb = object : ConnectivityManager.NetworkCallback() {
                override fun onAvailable(network: Network) = synchronized(lock) { lock.notifyAll() }
            }
            runCatching { connectivity.registerDefaultNetworkCallback(cb) }
            try {
                synchronized(lock) { lock.wait(ms) }
            } finally {
                runCatching { connectivity.unregisterNetworkCallback(cb) }
            }
        }
    }
}
