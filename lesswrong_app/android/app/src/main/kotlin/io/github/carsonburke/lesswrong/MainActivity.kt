package io.github.carsonburke.lesswrong

import android.content.Intent
import android.os.Build
import android.os.Bundle
import android.view.View
import com.ryanheise.audioservice.AudioServiceActivity
import com.ryanheise.audioservice.AudioServicePlugin
import io.flutter.embedding.engine.FlutterEngineCache

/**
 * Hands the link that launched the app to Dart in full.
 *
 * audio_service starts the engine itself, and passes on only the link's path:
 * without its host and its fragment, a link can't be told from the default
 * route, nor a comment from its post.
 */
class MainActivity : AudioServiceActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        // The engine outlives the activity while something is playing. It has
        // no use for an initial route by then.
        val runningEngine =
            FlutterEngineCache.getInstance().get(AudioServicePlugin.getFlutterEngineId())
        super.onCreate(savedInstanceState)
        // Flutter marks what has the focus. Android would outline the lot.
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            findViewById<View>(FLUTTER_VIEW_ID).defaultFocusHighlightEnabled = false
        }
        val link = launchLink
        if (runningEngine != null && savedInstanceState == null && link != null) {
            runningEngine.navigationChannel.pushRouteInformation(link)
        }
    }

    override fun getInitialRoute(): String? = launchLink ?: super.getInitialRoute()

    /** Null when reopened from the recents screen, which repeats the old intent. */
    private val launchLink: String?
        get() =
            intent
                ?.takeIf { it.action == Intent.ACTION_VIEW }
                ?.takeIf { it.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY == 0 }
                ?.dataString
}
