package com.vito.ifintract

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import android.content.Intent
import android.os.Bundle

/** Basic variant has no notification listener, queue, or notification bridge. */
class MainActivity : FlutterActivity() {
    private var chatMedia: ChatMediaBridge? = null
    override fun onCreate(savedInstanceState: Bundle?) { super.onCreate(savedInstanceState); hideFromRecents() }
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        chatMedia = ChatMediaBridge(this, flutterEngine.dartExecutor.binaryMessenger)
    }
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (chatMedia?.onActivityResult(requestCode, resultCode, data) != true) super.onActivityResult(requestCode, resultCode, data)
    }
    override fun onDestroy() { chatMedia?.close(); super.onDestroy() }
}
