package com.ledgr.ledgr_flutter

import android.os.Bundle
import androidx.core.view.WindowCompat
import io.flutter.embedding.android.FlutterActivity

class MainActivity : FlutterActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        // Opt into clean edge-to-edge system bar insets so Flutter's SafeArea
        // manages top status bar and bottom navigation bar padding with zero overlap.
        WindowCompat.setDecorFitsSystemWindows(window, false)
        super.onCreate(savedInstanceState)
    }
}
