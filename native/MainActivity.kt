package com.genmeet.genmeet_app

import android.app.KeyguardManager
import android.content.Context
import android.app.PictureInPictureParams
import android.content.res.Configuration
import android.os.Build
import android.util.Rational
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

// Lets the call screen ask Android to show the PIN / pattern / fingerprint prompt when the phone is locked.
class MainActivity : FlutterActivity() {
    private var pipChannel: MethodChannel? = null
    private var pipReady = false

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "genmeet/keyguard").setMethodCallHandler { call, result ->
            val km = getSystemService(Context.KEYGUARD_SERVICE) as KeyguardManager
            when (call.method) {
                "isLocked" -> result.success(km.isKeyguardLocked)
                "dismiss" -> {
                    if (!km.isKeyguardLocked || Build.VERSION.SDK_INT < Build.VERSION_CODES.O) {
                        result.success(true)
                    } else {
                        km.requestDismissKeyguard(this, object : KeyguardManager.KeyguardDismissCallback() {
                            override fun onDismissSucceeded() { result.success(true) }
                            override fun onDismissCancelled() { result.success(false) }
                            override fun onDismissError() { result.success(false) }
                        })
                    }
                }
                else -> result.notImplemented()
            }
        }
        // Picture in picture: float the class over other apps when the person leaves GenMeet.
        pipChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "genmeet/pip").also { ch ->
            ch.setMethodCallHandler { call, result ->
                when (call.method) {
                    "setReady" -> { pipReady = (call.arguments as? Boolean) ?: false; result.success(null) }
                    "enter" -> result.success(enterPip())
                    else -> result.notImplemented()
                }
            }
        }
    }

    private fun enterPip(): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return false
        return try {
            enterPictureInPictureMode(PictureInPictureParams.Builder().setAspectRatio(Rational(16, 9)).build())
        } catch (e: Exception) {
            false
        }
    }

    override fun onUserLeaveHint() {
        super.onUserLeaveHint()
        if (pipReady) enterPip()
    }

    override fun onPictureInPictureModeChanged(isInPictureInPictureMode: Boolean, newConfig: Configuration) {
        super.onPictureInPictureModeChanged(isInPictureInPictureMode, newConfig)
        pipChannel?.invokeMethod("pipChanged", isInPictureInPictureMode)
    }
}
