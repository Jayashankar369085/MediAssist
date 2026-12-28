
package com.example.mediassist

import android.content.ActivityNotFoundException
import android.content.Intent
import android.net.Uri
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val channelName = "mediassist/native"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            channelName
        ).setMethodCallHandler { call, result ->

            when (call.method) {
                "openDialer" -> {
                    val number = call.argument<String>("number")

                    if (number.isNullOrBlank()) {
                        result.error(
                            "INVALID_NUMBER",
                            "A phone number is required.",
                            null
                        )
                        return@setMethodCallHandler
                    }

                    try {
                        val intent = Intent(
                            Intent.ACTION_DIAL,
                            Uri.fromParts("tel", number, null)
                        )

                        startActivity(intent)
                        result.success(true)
                    } catch (e: ActivityNotFoundException) {
                        result.error(
                            "DIALER_UNAVAILABLE",
                            "No phone dialer is installed.",
                            null
                        )
                    } catch (e: Exception) {
                        result.error(
                            "DIALER_ERROR",
                            e.message ?: "Unable to open dialer.",
                            null
                        )
                    }
                }

                "shareText" -> {
                    val text = call.argument<String>("text")
                    val title = call.argument<String>("title")
                        ?: "Share Medical ID"

                    if (text.isNullOrBlank()) {
                        result.error(
                            "EMPTY_TEXT",
                            "There is no medical information to share.",
                            null
                        )
                        return@setMethodCallHandler
                    }

                    try {
                        val sendIntent = Intent(Intent.ACTION_SEND).apply {
                            type = "text/plain"
                            putExtra(Intent.EXTRA_TEXT, text)
                        }

                        startActivity(
                            Intent.createChooser(sendIntent, title)
                        )

                        result.success(true)
                    } catch (e: ActivityNotFoundException) {
                        result.error(
                            "SHARE_UNAVAILABLE",
                            "No application can share text on this device.",
                            null
                        )
                    } catch (e: Exception) {
                        result.error(
                            "SHARE_ERROR",
                            e.message ?: "Unable to open sharing menu.",
                            null
                        )
                    }
                }

                else -> result.notImplemented()
            }
        }
    }
}
