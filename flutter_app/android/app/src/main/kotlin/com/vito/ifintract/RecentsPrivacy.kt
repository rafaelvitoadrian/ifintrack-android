package com.vito.ifintract

import android.app.Activity
import android.os.Build

/** Balances stay out of the recent-apps preview (Android 13+); users can still take screenshots. */
fun Activity.hideFromRecents() {
    if (Build.VERSION.SDK_INT >= 33) setRecentsScreenshotEnabled(false)
}
