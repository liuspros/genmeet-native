package com.genmeet.genmeet_app

import android.app.KeyguardManager
import android.content.Context
import android.os.Build
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

// Lets the call screen ask Android to show the PIN / pattern / fingerprint prompt when the phone is locked.
class MainActivity : FlutterActivity() {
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
    }
}
