package com.libreamp.kashou

import android.content.ContentProvider
import android.content.ContentValues
import android.net.Uri
import android.os.ParcelFileDescriptor
import java.io.File
import java.io.FileNotFoundException
import java.io.IOException
import java.net.HttpURLConnection
import java.net.URL
import java.util.UUID

class ArtProvider : ContentProvider() {
    private val hosts = listOf(".ytimg.com", ".googleusercontent.com", ".ggpht.com")

    override fun onCreate() = true

    override fun openFile(uri: Uri, mode: String): ParcelFileDescriptor {
        val link = Uri.parse(uri.getQueryParameter("u") ?: throw FileNotFoundException())
        if (link.scheme != "https" || hosts.none { link.host.orEmpty().endsWith(it) }) throw FileNotFoundException()
        val cache = context!!.cacheDir
        val file = File(cache, "art_" + UUID.nameUUIDFromBytes(link.toString().toByteArray()))
        if (!file.exists()) {
            try {
                download(link, File.createTempFile("art", null, cache)).renameTo(file)
            } catch (e: IOException) {
                throw FileNotFoundException(e.message)
            }
        }
        return ParcelFileDescriptor.open(file, ParcelFileDescriptor.MODE_READ_ONLY)
    }

    private fun download(link: Uri, part: File): File {
        val conn = URL(link.toString()).openConnection() as HttpURLConnection
        conn.instanceFollowRedirects = false
        conn.connectTimeout = 8000
        conn.readTimeout = 8000
        try {
            if (conn.responseCode != 200) throw IOException("http ${conn.responseCode}")
            conn.inputStream.use { input -> part.outputStream().use { input.copyTo(it) } }
            return part
        } catch (e: IOException) {
            part.delete()
            throw e
        } finally {
            conn.disconnect()
        }
    }

    override fun getType(uri: Uri) = "image/jpeg"
    override fun query(uri: Uri, p: Array<String>?, s: String?, a: Array<String>?, o: String?) = null
    override fun insert(uri: Uri, values: ContentValues?) = null
    override fun update(uri: Uri, values: ContentValues?, s: String?, a: Array<String>?) = 0
    override fun delete(uri: Uri, s: String?, a: Array<String>?) = 0
}
