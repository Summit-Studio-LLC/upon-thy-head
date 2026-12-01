package dev.summitstudio.uponthyhead

import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import java.io.File
import java.io.IOException
import java.io.InputStream
import java.net.HttpURLConnection
import java.net.URL
import java.security.MessageDigest
import java.util.concurrent.CountDownLatch
import java.util.concurrent.LinkedBlockingQueue
import java.util.concurrent.Semaphore
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicInteger

class ModelStoreTest {
    @get:Rule val folder = TemporaryFolder()

    private val model = ByteArray(128) { it.toByte() }
    private val spec = ModelStore.Spec(
        "speech", "http://127.0.0.1/speech", model.size.toLong(),
        MessageDigest.getInstance("SHA-256").digest(model).joinToString("") { "%02x".format(it) },
    )

    private val part get() = File(folder.root, "speech.part")

    @Test
    fun wholeResponseIsCheckedAndInstalled() {
        val platform = TestPlatform(folder.root) { Response(200, model.inputStream(), spec.bytes) }
        val store = ModelStore(platform, {})
        store.download(spec)
        platform.nextRequestWorker().finish()

        assertArrayEquals(model, store.ready(spec)?.readBytes())
        assertFalse(part.exists())
        assertEquals(null, store.wanted())
    }

    @Test
    fun replaced416CannotDeleteTheNewPiece() = assertReplacementPieceSurvives(416)

    @Test
    fun replaced200CannotTruncateTheNewPiece() = assertReplacementPieceSurvives(200)

    private fun assertReplacementPieceSurvives(oldStatus: Int) {
        val oldResponse = WorkerGate()
        val newRead = WorkerGate()
        val requests = AtomicInteger()
        val prefix = model.copyOf(32)
        val platform = TestPlatform(folder.root) {
            when (requests.incrementAndGet()) {
                1 -> Response(oldStatus)
                2 -> Response(200, object : InputStream() {
                    private var sentPrefix = false

                    override fun read() = error("Expected a buffered read")

                    override fun read(b: ByteArray, off: Int, len: Int): Int {
                        if (sentPrefix) {
                            newRead.pause()
                            throw InterruptedException()
                        }
                        prefix.copyInto(b, off)
                        sentPrefix = true
                        return prefix.size
                    }
                })
                else -> throw InterruptedException()
            }
        }
        val store = ModelStore(platform, {}) { point ->
            if (point == ModelStore.Checkpoint.RESPONSE_OWNED && requests.get() == 1) {
                oldResponse.pause()
            }
        }
        part.writeBytes(byteArrayOf(-1))
        store.download(spec)
        val old = platform.nextRequestWorker()
        var replacement: Thread? = null
        try {
            oldResponse.awaitArrival()
            store.cancel(spec)
            store.download(spec)
            replacement = platform.nextRequestWorker()
            newRead.awaitArrival()
            assertArrayEquals(prefix, part.readBytes())

            oldResponse.release()
            old.finish()

            assertEquals("replacement piece length after HTTP $oldStatus", prefix.size.toLong(), part.length())
            assertArrayEquals(prefix, part.readBytes())
        } finally {
            oldResponse.release()
            newRead.release()
            old.finish()
            replacement?.finish()
        }
    }

    @Test
    fun cancelReturnsWhileTheWorkerIsStillParked() {
        val response = WorkerGate()
        val platform = TestPlatform(folder.root) { Response(200) }
        val store = ModelStore(platform, {}) { point ->
            if (point == ModelStore.Checkpoint.RESPONSE_OWNED) response.pause()
        }
        part.writeBytes(byteArrayOf(-1))
        store.download(spec)
        val worker = platform.nextRequestWorker()
        try {
            response.awaitArrival()
            // A join of the parked worker would throw immediately on this caller.
            Thread.currentThread().interrupt()
            try {
                store.cancel(spec)
            } catch (_: InterruptedException) {
                throw AssertionError("Cancel joined a live worker")
            } finally {
                Thread.interrupted()
            }
            assertTrue(worker.isAlive)
            assertFalse(part.exists())
            assertEquals(null, store.wanted())
        } finally {
            response.release()
            worker.finish()
        }
        assertFalse(part.exists())
    }

    // From PR #3 (OsintOwl): Cancel closes the connection, so a read stuck on the network ends now.
    @Test
    fun cancelClosesTheConnectionSoAStuckReadEnds() {
        val reading = CountDownLatch(1)
        val closed = CountDownLatch(1)
        val body = object : InputStream() {
            override fun read(): Int {
                reading.countDown()
                // as a socket read does: only closing the connection ends it
                if (!closed.await(10, TimeUnit.SECONDS)) throw AssertionError("never closed")
                throw IOException("Socket closed")
            }
        }
        val connection = object : HttpURLConnection(URL("http://127.0.0.1/speech")) {
            override fun connect() = Unit
            override fun disconnect() = closed.countDown()
            override fun usingProxy() = false
            override fun getResponseCode() = 200
            override fun getInputStream() = body
            override fun getContentLengthLong() = model.size.toLong()
        }
        val platform = TestPlatform(folder.root) { connection }
        val store = ModelStore(platform, {})
        store.download(spec)
        val worker = platform.nextRequestWorker()
        assertTrue("The worker never read", reading.await(10, TimeUnit.SECONDS))
        store.cancel(spec)
        assertTrue("Cancel did not close the connection", closed.await(1, TimeUnit.SECONDS))
        worker.finish()
        assertEquals(null, store.wanted())
    }

    @Test
    fun finishingWorkerCannotClearItsReplacement() {
        val oldFinish = WorkerGate()
        val newResponse = WorkerGate()
        val requests = AtomicInteger()
        val platform = TestPlatform(folder.root) {
            when (requests.incrementAndGet()) {
                1 -> Response(404)
                2 -> Response(200, model.inputStream(), spec.bytes) { newResponse.pause() }
                else -> error("Unexpected request")
            }
        }
        val store = ModelStore(platform, {}) { point ->
            if (point == ModelStore.Checkpoint.FINISH_OWNED && requests.get() == 1) {
                oldFinish.pause()
            }
        }
        store.download(spec)
        val old = platform.nextRequestWorker()
        var replacement: Thread? = null
        try {
            oldFinish.awaitArrival()
            store.cancel(spec)
            store.download(spec)
            replacement = platform.nextRequestWorker()
            newResponse.awaitArrival()

            oldFinish.release()
            old.finish()
            newResponse.release()
            replacement.finish()

            assertTrue("The replacement did not install its model", store.ready(spec) != null)
            assertArrayEquals(model, store.file(spec).readBytes())
        } finally {
            oldFinish.release()
            newResponse.release()
            old.finish()
            replacement?.finish()
        }
    }

    @Test
    fun replacedWorkerCannotReportAProblemAfterRemove() {
        val response = WorkerGate()
        val platform = TestPlatform(folder.root) { Response(404) }
        val store = ModelStore(platform, {}) { point ->
            if (point == ModelStore.Checkpoint.RESPONSE_OWNED) response.pause()
        }
        store.download(spec)
        val worker = platform.nextRequestWorker()
        try {
            // The worker owns its 404 but has not yet said so; Settings removes the model.
            response.awaitArrival()
            store.remove(spec)
            response.release()
            worker.finish()

            assertEquals("absent", store.describe(spec)["state"])
            assertEquals(null, store.describe(spec)["problem"])
        } finally {
            response.release()
            worker.finish()
        }
    }

    @Test
    fun sized200EndingShortIsResumed() {
        // A stack that ends a cut-off sized body without an error must not stop the download.
        val ranges = mutableListOf<String?>()
        val requests = AtomicInteger()
        val platform = TestPlatform(folder.root) {
            when (requests.incrementAndGet()) {
                1 -> Response(200, model.copyOf(64).inputStream(), spec.bytes) { ranges.add(it) }
                2 -> Response(206, model.copyOfRange(64, model.size).inputStream()) { ranges.add(it) }
                else -> throw InterruptedException()
            }
        }
        val store = ModelStore(platform, {})
        store.download(spec)
        platform.nextRequestWorker().finish()

        assertEquals(listOf(null, "bytes=64-"), ranges)
        assertArrayEquals(model, store.ready(spec)?.readBytes())
    }

    @Test
    fun sized200ThatNeverAdvancesStops() {
        // A server that says the right size, sends half, and ignores every Range would otherwise be
        // asked again for ever. The cap only ends the test if the download does not stop by itself.
        val requests = AtomicInteger()
        val platform = TestPlatform(folder.root) {
            if (requests.incrementAndGet() > 20) throw InterruptedException()
            Response(200, model.copyOf(64).inputStream(), spec.bytes)
        }
        val store = ModelStore(platform, {})
        store.download(spec)
        platform.nextRequestWorker().finish()

        assertEquals("server", store.describe(spec)["problem"])
        assertTrue("asked ${requests.get()} times", requests.get() < 20)
    }

    @Test
    fun aFailureCapturedBeforeRemoveIsNotShownAfterIt() {
        val posting = WorkerGate()
        val platform = TestPlatform(folder.root) { Response(404) }
        // The worker has said why it stopped and taken its snapshot, but not yet handed it over.
        platform.beforePost = { if (Thread.currentThread().name == "model-download") posting.pause() }
        val seen = java.util.Collections.synchronizedList(mutableListOf<Any?>())
        val store = ModelStore(platform, { seen.add(it["state"]) })
        store.download(spec)
        val worker = platform.nextRequestWorker()
        try {
            posting.awaitArrival()
            store.remove(spec)
            posting.release()
            worker.finish()

            assertEquals("absent", seen.last())
        } finally {
            posting.release()
            worker.finish()
        }
    }

    @Test
    fun aReplacedWorkerCannotSetTheNewDownloadsState() {
        val oldWait = WorkerGate()
        val oldWaiting = WorkerGate()
        val newResponse = WorkerGate()
        val requests = AtomicInteger()
        val dropped = object : InputStream() {
            override fun read() = error("Expected a buffered read")
            override fun read(b: ByteArray, off: Int, len: Int): Int = throw IOException("connection dropped")
        }
        val platform = TestPlatform(folder.root) {
            when (requests.incrementAndGet()) {
                1 -> Response(200, dropped, spec.bytes)
                2 -> Response(200, model.inputStream(), spec.bytes) { newResponse.pause() }
                else -> throw InterruptedException()
            }
        }
        platform.onWait = { if (requests.get() == 2) oldWaiting.pause() }
        val store = ModelStore(platform, {}) { point ->
            if (point == ModelStore.Checkpoint.WAITING_OWNED && requests.get() == 1) oldWait.pause()
        }
        store.download(spec)
        val old = platform.nextRequestWorker()
        var replacement: Thread? = null
        try {
            // The old worker lost its connection and still owns the download; Cancel and Download
            // replace it before it says it is waiting.
            oldWait.awaitArrival()
            store.cancel(spec)
            store.download(spec)
            replacement = platform.nextRequestWorker()
            newResponse.awaitArrival()
            oldWait.release()
            oldWaiting.awaitArrival()

            assertEquals("downloading", store.describe(spec)["state"])
        } finally {
            oldWait.release()
            oldWaiting.release()
            old.finish()
            newResponse.release()
            replacement?.finish()
        }
        assertArrayEquals(model, store.ready(spec)?.readBytes())
    }

    @Test
    fun aReplacedWorkerCannotPostOverTheNewDownloadsReady() {
        val oldResponse = WorkerGate()
        val newResponse = WorkerGate()
        val requests = AtomicInteger()
        val oldRef = java.util.concurrent.atomic.AtomicReference<Thread?>()
        val newRef = java.util.concurrent.atomic.AtomicReference<Thread?>()
        val platform = TestPlatform(folder.root) {
            when (requests.incrementAndGet()) {
                1 -> Response(404)
                2 -> Response(200, model.inputStream(), spec.bytes) { newResponse.pause() }
                else -> throw InterruptedException()
            }
        }
        // If the old worker, on its way out, posts at all, its snapshot was taken while the new
        // download was still downloading: let that one finish, and post "ready", first.
        platform.beforePost = {
            if (Thread.currentThread() === oldRef.get()) {
                newResponse.release()
                Thread.interrupted() // Cancel's interrupt, which would end the join at once
                newRef.get()?.join(10_000)
            }
        }
        val seen = java.util.Collections.synchronizedList(mutableListOf<Any?>())
        val store = ModelStore(platform, { seen.add(it["state"]) }) { point ->
            if (point == ModelStore.Checkpoint.RESPONSE_OWNED && requests.get() == 1) oldResponse.pause()
        }
        store.download(spec)
        val old = platform.nextRequestWorker().also { oldRef.set(it) }
        var replacement: Thread? = null
        try {
            oldResponse.awaitArrival()
            store.cancel(spec)
            store.download(spec)
            replacement = platform.nextRequestWorker().also { newRef.set(it) }
            newResponse.awaitArrival()
            oldResponse.release()
            old.finish()
            newResponse.release()
            replacement.finish()

            assertEquals("ready", seen.last())
        } finally {
            oldResponse.release()
            newResponse.release()
            old.finish()
            replacement?.finish()
        }
    }

    @Test
    fun startingOverAfter416ForgetsHowFarTheOldPieceGot() {
        // Byte 96 reached, the server will not resume (416), and the piece starts over: the new
        // piece keeps getting further, if never as far as 96 before a drop, and must not stop.
        fun cut(from: Int, to: Int) = object : InputStream() {
            private val bytes = model.copyOfRange(from, to).inputStream()
            override fun read() = error("Expected a buffered read")
            override fun read(b: ByteArray, off: Int, len: Int): Int {
                val n = bytes.read(b, off, len)
                if (n < 0) throw IOException("connection dropped")
                return n
            }
        }
        val answers = listOf(
            Response(200, cut(0, 96), spec.bytes),
            Response(416),
            Response(200, cut(0, 16), spec.bytes),
            Response(206, cut(16, 32)),
            Response(206, cut(32, 48)),
            Response(206, cut(48, 64)),
            Response(206, cut(64, 80)),
            Response(206, model.copyOfRange(80, 128).inputStream()),
        )
        val next = AtomicInteger()
        val platform = TestPlatform(folder.root) { answers.getOrNull(next.getAndIncrement()) ?: throw InterruptedException() }
        val store = ModelStore(platform, {})
        store.download(spec)
        platform.nextRequestWorker().finish()

        assertEquals(null, store.describe(spec)["problem"])
        assertArrayEquals(model, store.ready(spec)?.readBytes())
    }

    @Test
    fun removeNeverSaysReadyAfterTheModelIsGone() {
        File(folder.root, spec.name).writeBytes(model)
        val seen = mutableListOf<Any?>()
        val store = ModelStore(TestPlatform(folder.root) { error("No request expected") }, { seen.add(it["state"]) })
        store.remove(spec)

        assertEquals(listOf("absent"), seen)
    }

    @Test
    fun short200WithoutContentLengthStopsAsServerProblem() {
        val short = model.copyOf(64)
        val store = downloadWithResponses(
            listOf(null), 0,
            200 to short.inputStream(),
            200 to short.inputStream(),
        )

        assertEquals("server", store.describe(spec)["problem"])
    }

    @Test
    fun short206RestartsOnceThenStopsOnShort200() {
        part.writeBytes(model.copyOf(32))
        val store = downloadWithResponses(
            listOf("bytes=32-", "bytes=64-", null), 1,
            206 to model.copyOfRange(32, 64).inputStream(),
            416 to ByteArray(0).inputStream(),
            200 to model.copyOf(64).inputStream(),
            200 to model.copyOf(64).inputStream(),
        )

        assertEquals("server", store.describe(spec)["problem"])
    }

    @Test
    fun readFailureWaitsAndResumesFromTheBytesWritten() {
        val dropping = object : InputStream() {
            private val prefix = model.copyOf(64).inputStream()

            override fun read() = error("Expected a buffered read")

            override fun read(b: ByteArray, off: Int, len: Int): Int {
                val n = prefix.read(b, off, len)
                if (n < 0) throw IOException("connection dropped")
                return n
            }
        }
        val store = downloadWithResponses(
            listOf(null, "bytes=64-"), 1,
            200 to dropping,
            206 to model.copyOfRange(64, model.size).inputStream(),
        )

        assertArrayEquals(model, store.ready(spec)?.readBytes())
    }

    private fun downloadWithResponses(
        expectedRanges: List<String?>,
        expectedWaits: Int,
        vararg responses: Pair<Int, InputStream>,
    ): ModelStore {
        val ranges = mutableListOf<String?>()
        var next = 0
        val platform = TestPlatform(folder.root) {
            // Cap retries by attempt count so an unexpected retry fails an assertion.
            val (status, body) = responses.getOrNull(next++) ?: throw InterruptedException()
            Response(status, body) { range -> ranges.add(range) }
        }
        val store = ModelStore(platform, {})
        store.download(spec)
        platform.nextRequestWorker().finish()

        assertEquals("Range headers before stopping", expectedRanges, ranges)
        assertEquals("connection waits before stopping", expectedWaits, platform.networkWaits)
        return store
    }

    private class WorkerGate {
        private val arrived = CountDownLatch(1)
        private val proceed = Semaphore(0)

        fun pause() {
            arrived.countDown()
            proceed.acquireUninterruptibly()
        }

        fun awaitArrival() {
            assertTrue("The worker did not reach the gate", arrived.await(10, TimeUnit.SECONDS))
        }

        fun release() = proceed.release()
    }

    private class TestPlatform(
        override val dir: File,
        private val respond: () -> HttpURLConnection,
    ) : ModelStore.Platform {
        private val requests = LinkedBlockingQueue<Thread>()
        @Volatile private var spec: ModelStore.Spec? = null

        override fun wanted() = spec
        override fun remember(spec: ModelStore.Spec) { this.spec = spec }
        override fun forget() { spec = null }
        override fun freeBytes() = Long.MAX_VALUE
        override fun network() = true to false
        @Volatile var beforePost: () -> Unit = {}
        @Volatile var onWait: () -> Unit = {}

        override fun post(action: () -> Unit) {
            beforePost()
            action()
        }
        override fun openConnection(url: String): HttpURLConnection {
            requests.add(Thread.currentThread())
            return respond()
        }
        var networkWaits = 0
            private set

        override fun waitForNetwork(ms: Long) {
            networkWaits++
            onWait()
        }

        fun nextRequestWorker(): Thread =
            checkNotNull(requests.poll(10, TimeUnit.SECONDS)) { "The worker did not request a response" }
    }

    private class Response(
        private val status: Int,
        private val body: InputStream = ByteArray(0).inputStream(),
        private val length: Long = -1,
        private val beforeResponse: (String?) -> Unit = {},
    ) : HttpURLConnection(URL("http://127.0.0.1/speech")) {
        override fun connect() = Unit
        override fun disconnect() = Unit
        override fun usingProxy() = false
        override fun getResponseCode(): Int {
            beforeResponse(getRequestProperty("Range"))
            return status
        }
        override fun getInputStream() = body
        override fun getContentLengthLong() = length
    }

    private fun Thread.finish() {
        join(10_000)
        assertTrue("The worker did not finish", !isAlive)
    }
}
