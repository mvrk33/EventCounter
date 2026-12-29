package com.mvrk.event_counter

import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.util.Log
import java.security.MessageDigest

/**
 * The link to Spendlight, a money planner by the same developer, if it is on this phone. This app always
 * starts the talk, see "Spendlight" in docs/architecture.md. Nothing goes over the internet.
 */
object SpendlightLink {
    private const val PACKAGE = "io.github.mvrk33.spendlight"
    private val PROVIDER: Uri = Uri.parse("content://$PACKAGE.link")

    /** Of the certificate of its releases. */
    private const val CERTIFICATE = "2287f07658d4fcea995a623cf44656269e8d819110782002ebf3ee887ee44479"

    /** Far more than a few hundred bills need. */
    private const val LONGEST = 500_000

    /** What may be asked for, and what goes with it. */
    private val FIELDS = listOf("what", "name", "day", "kind", "eventId", "id")

    /** What Spendlight shares, or null if it is not there or too old for this. */
    fun read(context: Context): Map<String, Any?>? {
        val shares = call(context, "hello") { hello ->
            if (hello.getInt("version") < 1) null else hello.getBoolean("shares")
        } ?: return null
        val json = if (shares) call(context, "dates") { it.getString("json") } else null
        return mapOf("shares" to shares, "json" to json?.takeIf { it.length <= LONGEST })
    }

    /** Tells Spendlight what to open. It asks for its PIN first, and saves nothing by itself. */
    fun ask(context: Context, wish: Map<String, String?>): Boolean {
        val extras = Bundle()
        for (field in FIELDS) wish[field]?.let { extras.putString(field, it) }
        return call(context, "ask", extras) { it.getBoolean("ok") } ?: false
    }

    /** The same way as its icon does. */
    fun intent(context: Context): Intent? =
        context.packageManager.getLaunchIntentForPackage(PACKAGE)

    /** What [take] finds in the answer. Unpacking it can fail as well. */
    private fun <T> call(
        context: Context, method: String, extras: Bundle? = null, take: (Bundle) -> T?,
    ): T? = try {
        if (isGenuine(context)) {
            context.contentResolver.call(PROVIDER, method, null, extras)?.let(take)
        } else {
            null
        }
    } catch (e: Exception) {
        // Not there, too old, or it does not answer. The app works without it.
        Log.i("EventCounter", "Spendlight did not answer: ${e.javaClass.simpleName}")
        null
    }

    /** Another app could have taken the name, or only that of the provider, which older versions lack. */
    private fun isGenuine(context: Context): Boolean {
        val owner = context.packageManager.resolveContentProvider("$PACKAGE.link", 0)?.packageName
        if (owner != PACKAGE) return false
        val theirs = certificateOf(context, PACKAGE) ?: return false
        // Two test builds on the computer of a developer have the same key.
        return theirs == CERTIFICATE || theirs == certificateOf(context, context.packageName)
    }

    /** The SHA-256 of the certificate [name] is signed with now, or null if it is not installed. */
    @Suppress("DEPRECATION")
    private fun certificateOf(context: Context, name: String): String? {
        val packages = context.packageManager
        val signers = try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                packages.getPackageInfo(name, PackageManager.GET_SIGNING_CERTIFICATES)
                    .signingInfo?.apkContentsSigners
            } else {
                packages.getPackageInfo(name, PackageManager.GET_SIGNATURES).signatures
            }
        } catch (_: PackageManager.NameNotFoundException) {
            null
        }
        val only = signers?.singleOrNull() ?: return null
        return MessageDigest.getInstance("SHA-256").digest(only.toByteArray())
            .joinToString("") { "%02x".format(it) }
    }
}
