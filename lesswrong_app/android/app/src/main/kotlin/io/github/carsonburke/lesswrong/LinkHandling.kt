package io.github.carsonburke.lesswrong

import android.content.Context
import android.content.Intent
import android.content.pm.verify.domain.DomainVerificationManager
import android.content.pm.verify.domain.DomainVerificationUserState
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.annotation.RequiresApi
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/**
 * Tells Dart whether links to the site open in the app, and opens the system's
 * page where that is decided. Both came with Android 12.
 */
object LinkHandling {
    private const val CHANNEL = "io.github.carsonburke.lesswrong/link_handling"

    fun register(messenger: BinaryMessenger, context: Context) {
        MethodChannel(messenger, CHANNEL).setMethodCallHandler { call, reply ->
            when {
                Build.VERSION.SDK_INT < Build.VERSION_CODES.S -> reply.success(null)
                call.method == "isOn" -> reply.success(isOn(context))
                call.method == "openSettings" -> {
                    openSettings(context)
                    reply.success(null)
                }
                else -> reply.notImplemented()
            }
        }
    }

    @RequiresApi(Build.VERSION_CODES.S)
    private fun isOn(context: Context): Boolean? {
        val state =
            context
                .getSystemService(DomainVerificationManager::class.java)
                ?.getDomainVerificationUserState(context.packageName) ?: return null
        return state.isLinkHandlingAllowed &&
            state.hostToStateMap.values.none {
                it == DomainVerificationUserState.DOMAIN_STATE_NONE
            }
    }

    @RequiresApi(Build.VERSION_CODES.S)
    private fun openSettings(context: Context) {
        context.startActivity(
            Intent(
                Settings.ACTION_APP_OPEN_BY_DEFAULT_SETTINGS,
                Uri.fromParts("package", context.packageName, null),
            ).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
        )
    }
}
