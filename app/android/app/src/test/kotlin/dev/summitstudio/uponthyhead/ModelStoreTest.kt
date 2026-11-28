package dev.summitstudio.uponthyhead

import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import java.io.File
import java.io.InputStream
import java.net.HttpURLConnection
import java.net.URL
import java.security.MessageDigest
import java.util.concurrent.LinkedBlockingQueue
import java.util.concurrent.TimeUnit

class ModelStoreTest {
    @get:Rule val folder = TemporaryFolder()

    private val model = ByteArray(128) { it.toByte() }
    private val spec = ModelStore.Spec(
        "speech", "http://127.0.0.1/speech", model.size.toLong(),
        MessageDigest.getInstance("SHA-256").digest(model).joinToString("") { "%02x".format(it) },
    )

    @Test
    fun wholeResponseIsCheckedAndInstalled() {
        val platform = TestPlatform(folder.root) { Response(200, model.inputStream(), spec.bytes) }
        val store = ModelStore(platform, {})
        store.download(spec)
        platform.nextRequestWorker().finish()

        assertArrayEquals(model, store.ready(spec)?.readBytes())
        assertFalse(File(folder.root, "speech.part").exists())
        assertEquals(null, store.wanted())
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
        override fun post(action: () -> Unit) = action()
        override fun openConnection(url: String): HttpURLConnection {
            requests.add(Thread.currentThread())
            return respond()
        }
        override fun waitForNetwork(ms: Long) = Unit

        fun nextRequestWorker(): Thread =
            checkNotNull(requests.poll(10, TimeUnit.SECONDS)) { "The worker did not request a response" }
    }

    private class Response(
        private val status: Int,
        private val body: InputStream = ByteArray(0).inputStream(),
        private val length: Long = -1,
    ) : HttpURLConnection(URL("http://127.0.0.1/speech")) {
        override fun connect() = Unit
        override fun disconnect() = Unit
        override fun usingProxy() = false
        override fun getResponseCode() = status
        override fun getInputStream() = body
        override fun getContentLengthLong() = length
    }

    private fun Thread.finish() {
        join(10_000)
        assertTrue("The worker did not finish", !isAlive)
    }
}
