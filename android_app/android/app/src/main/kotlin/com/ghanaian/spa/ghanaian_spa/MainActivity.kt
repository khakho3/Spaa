package com.ghanaian.spa.ghanaian_spa

import android.content.Intent
import android.content.pm.ActivityInfo
import android.media.AudioAttributes
import android.media.SoundPool
import android.os.Bundle
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import kotlin.random.Random

/** From this width up, the table and the hand both fit with the screen on its side. */
private const val TABLET_WIDTH_DP = 600

/** Named after SpaSound in lib/effects/feedback.dart. */
private val sounds = mapOf(
    "riffle" to R.raw.riffle,
    "slap" to R.raw.slap,
    "whoosh" to R.raw.whoosh,
    "thud" to R.raw.thud,
    "deal" to R.raw.deal,
    "turn" to R.raw.turn,
    "tick" to R.raw.tick,
    "trick" to R.raw.trick,
    "dry" to R.raw.dry,
    "match" to R.raw.match,
    "lost" to R.raw.lost,
)

/** Answers lib/services/phone_bridge.dart. */
class MainActivity : FlutterActivity() {
    private val player: SoundPool by lazy {
        SoundPool.Builder()
            .setMaxStreams(6)
            .setAudioAttributes(
                AudioAttributes.Builder()
                    .setUsage(AudioAttributes.USAGE_GAME)
                    .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                    .build(),
            )
            .build()
    }
    private var samples: Map<String, Int> = emptyMap()

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        if (resources.configuration.smallestScreenWidthDp < TABLET_WIDTH_DP) {
            requestedOrientation = ActivityInfo.SCREEN_ORIENTATION_USER_PORTRAIT
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        samples = sounds.mapValues { (_, file) -> player.load(this, file, 1) }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "ghanaian_spa/phone")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "playSound" -> playSound(call.arguments as String)
                    "keepAwake" -> keepAwake(call.arguments as Boolean)
                    "share" -> share(call.arguments as String)
                    else -> return@setMethodCallHandler result.notImplemented()
                }
                result.success(null)
            }
    }

    override fun onDestroy() {
        player.release()
        super.onDestroy()
    }

    private fun playSound(name: String) {
        val sample = samples[name] ?: return
        // Riffled cards would sound like a machine if every one were the same.
        val speed = if (name == "riffle") 0.85f + Random.nextFloat() * 0.45f else 1f
        player.play(sample, 1f, 1f, 1, 0, speed)
    }

    private fun keepAwake(awake: Boolean) {
        if (awake) {
            window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        } else {
            window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        }
    }

    private fun share(text: String) {
        val message = Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_TEXT, text)
        startActivity(Intent.createChooser(message, null))
    }
}
