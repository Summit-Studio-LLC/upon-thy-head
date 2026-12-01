package dev.summitstudio.uponthyhead

import android.content.Context
import android.content.Intent
import android.content.pm.ActivityInfo
import android.os.Bundle
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.FlutterEngineCache
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * The Android app: the Flutter view, edge to edge, and the native side of every channel the Dart
 * code calls (the iPhone's are the Swift files in ios/Runner).
 *
 * Built so far: recording (SpeechChannel, SegmentRecorder, RecordingService), writing the words on
 * the phone with a model downloaded with the person's consent (WordsChannel, WhisperEngine,
 * ModelStore), listening back on the
 * review page (PlayerChannel), keeping the screen awake while a recording listens, the link's
 * cryptography (LinkChannel), sharing and receiving blessings by link, text, PDF and file
 * (ShareChannel, BlessingFiles), the app lock and the recent-apps cover (LockChannel), approximate
 * location (LocationChannel), the version, and opening this app's page in the system Settings.
 * The one thing left is the phone check page (test builds only), a stand-in that answers safely:
 * see [NotYet] and "Stand-ins" in docs/android-plan.md.
 *
 * One Flutter engine for the whole process: the first activity makes it (with the flags it was
 * started with) and it is kept, so a new activity (Android's "Don't keep activities", or the system
 * reclaiming a hidden screen) finds the recording screen exactly as it was, still listening.
 */
class MainActivity : FlutterActivity() {
    companion object {
        /** Activities started now: a new one can start before the old one stops. */
        private val started = HashSet<MainActivity>()

        /** The app is on screen. The recording glow follows the microphone only then (SegmentRecorder). */
        @Volatile var visible = false
            private set

        private const val ENGINE = "main"
        private var registered = false
        // the screen-on flag belongs to one window; Dart asks only at Begin, so a new activity
        // has to be told again
        private var awake = false
    }

    @Deprecated("Android's share sheet is started for a result, to hear when it closes")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        @Suppress("DEPRECATION")
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == ShareChannel.REQUEST) ShareChannel.closed()
    }

    override fun provideFlutterEngine(context: Context): FlutterEngine? = FlutterEngineCache.getInstance().get(ENGINE)

    override fun shouldDestroyEngineWithHost(): Boolean = false

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        LockChannel.prompting = false
        SpeechChannel.answered(requestCode)
        LocationChannel.answered(requestCode)
        PhoneCheck.answered(requestCode, permissions, grantResults)
        LockChannel.questionGone(this)
    }

    override fun onStart() {
        super.onStart()
        started.add(this)
        visible = true
        LockChannel.came(this)
    }

    override fun onWindowFocusChanged(hasFocus: Boolean) {
        super.onWindowFocusChanged(hasFocus)
        LockChannel.focus(this, hasFocus)
    }

    override fun onStop() {
        started.remove(this)
        visible = started.isNotEmpty()
        // listening back goes on with the screen locked or the app out of sight (PlaybackService)
        // out of sight: the time is noted for the lock, and with the lock on the plain ground covers the app
        LockChannel.left(this)
        super.onStop()
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        // Drawn under the status and navigation bars (Android 15 and later insist; this makes 13
        // and 14 the same). Flutter reports the bars' sizes as padding, as on iPhone.
        window.setDecorFitsSystemWindows(false)
        super.onCreate(savedInstanceState)
        if (awake) window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        // with the lock on, recent apps never shows the app (a new activity is told again)
        LockChannel.apply(this)
        if (!registered) {
            ShareChannel.register(applicationContext)
            registered = true
        }
        // the link or file this activity was opened with; not again when Android recreates it (it
        // keeps the old intent) or when it is reopened from recent apps
        if (savedInstanceState == null && (intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY) == 0) receive(intent)
        // Upright on phones; tablets turn freely, as the iPad does. (Android 16 ignores a fixed
        // orientation on large screens anyway.)
        if (resources.configuration.smallestScreenWidthDp < 600) {
            requestedOrientation = ActivityInfo.SCREEN_ORIENTATION_PORTRAIT
        }
    }

    /** A blessing link this activity was opened with (`https://uponthyhead.app/b/<id>#<key>`). */
    private fun linkOf(i: Intent?): String? {
        val u = i?.data ?: return null
        if (i.action != Intent.ACTION_VIEW || u.scheme != "https" || u.host != "uponthyhead.app") return null
        return if (u.path?.startsWith("/b/") == true) u.toString() else null
    }

    /** A blessing link (handed to Dart whole, fragment and all; never logged: it holds the key) or a
     *  blessing file (VIEW from Files, Gmail, WhatsApp; SEND into the app) this intent carries. */
    private fun receive(i: Intent?) {
        val place = shortcutOf(i)
        if (place != null) return ShareChannel.shortcut(place)
        ShareChannel.incoming(this, i, linkOf(i))
    }

    /** A launcher shortcut (res/xml/shortcuts.xml): where it leads, as Dart reads it. */
    private fun shortcutOf(i: Intent?): String? = when (i?.action) {
        "dev.summitstudio.uponthyhead.RECORD" -> "record"
        "dev.summitstudio.uponthyhead.HOME" -> "home"
        else -> null
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        receive(intent)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        val cache = FlutterEngineCache.getInstance()
        // a kept engine has its plugins already
        if (cache.get(ENGINE) !== flutterEngine) super.configureFlutterEngine(flutterEngine)
        cache.put(ENGINE, flutterEngine)
        val m = flutterEngine.dartExecutor.binaryMessenger
        MethodChannel(m, "upon_thy_head/keep_awake").setMethodCallHandler(::keepAwake)
        val speech = MethodChannel(m, "upon_thy_head/speech")
        speech.setMethodCallHandler(SpeechChannel({ this }, applicationContext))
        SpeechChannel.channel = speech
        val lock = MethodChannel(m, "upon_thy_head/lock")
        lock.setMethodCallHandler(LockChannel({ this }, applicationContext))
        LockChannel.channel = lock
        val words = MethodChannel(m, "upon_thy_head/words")
        words.setMethodCallHandler(WordsChannel.shared(applicationContext))
        WordsChannel.channel = words
        MethodChannel(m, "upon_thy_head/location").setMethodCallHandler(LocationChannel({ this }, applicationContext))
        val player = MethodChannel(m, "upon_thy_head/player")
        player.setMethodCallHandler(PlayerChannel.get(this))
        PlayerChannel.get(this).channel = player
        MethodChannel(m, "upon_thy_head/link").setMethodCallHandler(LinkChannel(applicationContext))
        MethodChannel(m, "upon_thy_head/proof").setMethodCallHandler(ProofChannel(applicationContext))
        val share = MethodChannel(m, "upon_thy_head/share")
        ShareChannel.channel = share
        share.setMethodCallHandler { call, result -> ShareChannel.handle({ this }, applicationContext, call, result) }
        // the phone check (test builds): only an apk built with --dart-define=PHONE_CHECK=true
        // carries its prepared recordings (build.gradle.kts); any other answers "unavailable"
        MethodChannel(m, "upon_thy_head/check").setMethodCallHandler(
            if (PhoneCheck.bundled(applicationContext)) PhoneCheck({ this }, applicationContext) else MethodChannel.MethodCallHandler(NotYet::check),
        )
        // upon_thy_head/language_menu/<id> is never called here: on Android the Dart side draws the
        // language menu itself (lib/record/language_menu.dart).
    }

    /** lib/record/keep_awake.dart: the screen stays on while a recording listens. */
    private fun keepAwake(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "get" -> result.success(
                (window.attributes.flags and WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON) != 0,
            )
            "set" -> {
                awake = call.arguments == true
                if (awake) {
                    window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                } else {
                    window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                }
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }
}

/**
 * What Android cannot do yet, answered the way the Dart side's "not available" paths expect. Each
 * answer is the iPhone channel's own shape (same method names and keys) with the value that means
 * "this phone cannot", never one that means "done". Error code "unavailable" is the one the Dart
 * side already reads as "not on this phone" (lib/record/speech.dart).
 */
object NotYet {
    private fun no(result: MethodChannel.Result, what: String) =
        result.error("unavailable", "$what is not built on Android yet", null)

    /** The phone check, in a build that did not bundle its recordings ([PhoneCheck] otherwise). */
    fun check(call: MethodCall, result: MethodChannel.Result) = no(result, "The phone check")
}
