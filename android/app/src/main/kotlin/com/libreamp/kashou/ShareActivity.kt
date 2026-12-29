package com.libreamp.kashou

import android.app.Activity
import android.content.Intent
import android.net.Uri
import android.os.Bundle
import android.widget.Toast

class ShareActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val link = Regex("https?://\\S+").find(intent.getStringExtra(Intent.EXTRA_TEXT).orEmpty())?.value
        val host = link?.let { Uri.parse(it).host }.orEmpty()
        if (host == "youtu.be" || host == "youtube.com" || host.endsWith(".youtube.com")) {
            startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(link), this, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        } else {
            Toast.makeText(this, "Kashou only opens YouTube links", Toast.LENGTH_SHORT).show()
        }
        finish()
    }
}
