package dev.summitstudio.uponthyhead

import android.content.Context
import android.util.Base64
import com.google.android.gms.tasks.Task
import com.google.android.play.core.integrity.IntegrityManagerFactory
import com.google.android.play.core.integrity.StandardIntegrityException
import com.google.android.play.core.integrity.StandardIntegrityManager.PrepareIntegrityTokenRequest
import com.google.android.play.core.integrity.StandardIntegrityManager.StandardIntegrityTokenProvider
import com.google.android.play.core.integrity.StandardIntegrityManager.StandardIntegrityTokenRequest
import com.google.android.play.core.integrity.model.StandardIntegrityErrorCode.INTEGRITY_TOKEN_PROVIDER_INVALID
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.security.MessageDigest

/**
 * Proof that a request to make a link comes from this app, for lib/share/proof.dart, on
 * `upon_thy_head/proof` (website/PROTOCOL.md §4, "Proof of the app"). Google's Play Integrity,
 * standard request, asked afresh for each create: requestHash = SHA-256 of the binding the app
 * sends (the request, the service's challenge and the digest of the locked bytes), as base64url
 * without padding. The Cloud project number comes from the service with the challenge; with none
 * (Play Integrity not set up yet) no proof is asked for. Nothing is kept on the phone, and nothing
 * here logs a binding, token or error.
 *
 *  - `prove` {clientData, project} → {platform: "android", token}, or null: no project, not installed
 *    by the Play Store (a sideload, an emulator, a debug build), or Play services refusing. Google
 *    would still hand a sideloaded app a token, one the service refuses; asking only for an app the
 *    Play Store installed keeps such a phone on the create without proof.
 *  - `keep`, `forget`: nothing to do on Android (only iOS keeps an attested key)
 */
class ProofChannel(private val context: Context) : MethodChannel.MethodCallHandler {
    // Preparing (warming) the token provider is slow and rate limited by Play, so it is done once
    // per project and shared, including while it is still in flight.
    private var prepared: Pair<Long, Task<StandardIntegrityTokenProvider>>? = null
    private var preparedAt = 0L

    init {
        // the version before kept a pass here; passes are gone, so is the file
        context.deleteSharedPreferences("proof")
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "prove" -> {
                val clientData = call.argument<String>("clientData")
                val project = call.argument<String>("project")?.toLongOrNull()
                if (clientData == null || project == null || !fromPlay()) return result.success(null)
                val hash = Base64.encodeToString(
                    MessageDigest.getInstance("SHA-256").digest(clientData.toByteArray(Charsets.UTF_8)),
                    Base64.URL_SAFE or Base64.NO_PADDING or Base64.NO_WRAP,
                )
                request(project, hash, result, retry = true)
            }
            "keep", "forget" -> result.success(null)
            else -> result.notImplemented()
        }
    }

    private fun fromPlay(): Boolean = try {
        context.packageManager.getInstallSourceInfo(context.packageName).installingPackageName == "com.android.vending"
    } catch (e: Exception) {
        false
    }

    private fun request(project: Long, hash: String, result: MethodChannel.Result, retry: Boolean) {
        // a warm-up still not done after a minute is never going to be: start another
        val stalled = prepared?.second?.isComplete == false && System.currentTimeMillis() - preparedAt > 60_000
        val task = try {
            prepared?.takeIf { it.first == project && !stalled }?.second
                ?: IntegrityManagerFactory.createStandard(context.applicationContext)
                    .prepareIntegrityToken(PrepareIntegrityTokenRequest.builder().setCloudProjectNumber(project).build())
                    .also { prepared = project to it; preparedAt = System.currentTimeMillis() }
        } catch (e: Exception) {
            return result.success(null)
        }
        task.addOnSuccessListener { provider ->
            provider.request(StandardIntegrityTokenRequest.builder().setRequestHash(hash).build())
                .addOnSuccessListener { token -> result.success(mapOf("platform" to "android", "token" to token.token())) }
                .addOnFailureListener { error ->
                    // a provider Play no longer honours is prepared again, once
                    val invalid = (error as? StandardIntegrityException)?.errorCode == INTEGRITY_TOKEN_PROVIDER_INVALID
                    if (invalid && prepared?.second === task) prepared = null
                    if (invalid && retry) request(project, hash, result, retry = false)
                    else result.success(null)
                }
        }.addOnFailureListener {
            // a failed warm-up is not kept, so the next create tries again
            if (prepared?.second === task) prepared = null
            result.success(null)
        }
    }
}
