package com.racz.tv.racz_tv

import android.view.View
import android.view.ViewGroup
import com.pichillilorenzo.flutter_inappwebview_android.webview.in_app_webview.InAppWebView
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "com.racz.tv/webview_guard",
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "attachNativeGuard" -> {
                    val viewId = call.argument<Int>("viewId")
                    val attached = attachNativeWebViewGuard(flutterEngine, viewId)
                    result.success(attached)
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun attachNativeWebViewGuard(flutterEngine: FlutterEngine, viewId: Int?): Boolean {
        val targetView: View? = if (viewId != null) {
            flutterEngine.platformViewsController.getPlatformViewById(viewId)
                ?: flutterEngine.platformViewsController2.getPlatformViewById(viewId)
        } else {
            null
        }
        val found = findInAppWebView(targetView)
            ?: findInAppWebView(window?.decorView)
        if (found != null) {
            RaczNativeWebViewGuard.attachTo(found)
            return true
        }
        return false
    }

    private fun findInAppWebView(root: View?): InAppWebView? {
        if (root == null) return null
        if (root is InAppWebView) return root
        if (root is ViewGroup) {
            for (i in 0 until root.childCount) {
                val child = findInAppWebView(root.getChildAt(i))
                if (child != null) return child
            }
        }
        return null
    }
}
