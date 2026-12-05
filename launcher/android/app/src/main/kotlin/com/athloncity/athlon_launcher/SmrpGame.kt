package com.athloncity.athlon_launcher

import android.app.Activity
import android.content.ComponentName
import android.content.Intent
import android.content.pm.PackageManager
import android.util.AtomicFile
import java.io.File
import java.io.InputStream
import java.util.UUID
import java.util.zip.ZipInputStream

internal class SmrpGame(private val activity: Activity) {
    private val gameActivity = ComponentName(activity.packageName, "com.athloncity.game.SmrpActivity")

    @Suppress("DEPRECATION")
    fun status(): String {
        try {
            activity.packageManager.getActivityInfo(gameActivity, 0)
        } catch (_: PackageManager.NameNotFoundException) {
            return "external"
        }
        val libDir = File(activity.applicationInfo.nativeLibraryDir)
        if (!File(libDir, "libGTASA.so").isFile ||
            !File(libDir, "libsamp.so").isFile ||
            !File(libDir, "libbass.so").isFile ||
            runCatching { activity.assets.open("assetfile.txt").use { } }.isFailure
        ) {
            return "runtimeRequired"
        }
        return if (cacheRoot()?.let(::hasGameData) == true) {
            "ready"
        } else {
            "cacheRequired"
        }
    }

    fun play(host: String, port: Int, nickname: String) {
        require(host.length <= 253 && HOST.matches(host) && port in 1..65535) {
            "Enter a valid server address."
        }
        require(NICKNAME.matches(nickname)) {
            "Use 3–24 letters, digits, or SA-MP nickname symbols."
        }
        check(status() == "ready") { "The embedded game client needs its runtime and game files." }

        val root = checkNotNull(cacheRoot())
        val config = AtomicFile(File(root, "SAMP/settings.ini"))
        val lines = if (config.baseFile.exists()) {
            config.openRead().bufferedReader().use { it.readLines() }
        } else {
            emptyList()
        }
        val content = updateClientSection(lines, host, port, nickname)
        val stream = config.startWrite()
        try {
            stream.write(content.toByteArray(Charsets.UTF_8))
            config.finishWrite(stream)
        } catch (error: Exception) {
            config.failWrite(stream)
            throw error
        }

        activity.startActivity(
            Intent().setComponent(gameActivity).putExtra("athlon.serverAddress", "$host:$port"),
        )
    }

    fun importCache(input: InputStream) = synchronized(cacheLock) {
        val target = checkNotNull(cacheRoot()) { "App storage is unavailable." }
        check(!target.exists()) { "The game cache is already installed." }
        val parent = checkNotNull(target.parentFile)
        parent.listFiles { file -> file.name.startsWith(".athlon-import-") }
            ?.forEach { it.deleteRecursively() }
        val staging = File(parent, ".athlon-import-${UUID.randomUUID()}")
        check(staging.mkdir()) { "Could not prepare storage for the import." }

        try {
            extract(input, staging)
            check(hasGameData(staging)) {
                "The ZIP must contain the SMRP data and models or texdb folders, optionally inside files/."
            }
            check(staging.renameTo(target)) { "Could not install the imported game files." }
        } finally {
            if (staging.exists()) staging.deleteRecursively()
        }
    }

    private fun cacheRoot() =
        activity.getExternalFilesDir(null)?.let { File(it, "smrp-cache") }

    private fun extract(input: InputStream, staging: File) {
        val prefix = staging.canonicalPath + File.separator
        ZipInputStream(input.buffered()).use { zip ->
            while (true) {
                val entry = zip.nextEntry ?: break
                val path = entry.name.replace('\\', '/').removePrefix("./")
                    .removePrefix("files/").trimEnd('/')
                if (path.isEmpty()) {
                    zip.closeEntry()
                    continue
                }

                val destination = File(staging, path).canonicalFile
                check(!path.startsWith('/') && destination.path.startsWith(prefix)) {
                    "The ZIP contains an invalid file path."
                }

                if (entry.isDirectory) {
                    destination.mkdirs()
                } else if (!path.equals("SAMP/settings.ini", ignoreCase = true)) {
                    check(!destination.exists()) { "The ZIP has duplicate files." }
                    destination.parentFile?.mkdirs()
                    destination.outputStream().use { zip.copyTo(it, 64 * 1024) }
                }
                zip.closeEntry()
            }
        }
    }

    private fun hasGameData(root: File): Boolean =
        hasFiles(root, "data") && (hasFiles(root, "models") || hasFiles(root, "texdb"))

    private fun hasFiles(root: File, path: String) =
        File(root, path).listFiles()?.any { it.isFile || it.isDirectory } == true

    private fun updateClientSection(
        lines: List<String>,
        host: String,
        port: Int,
        nickname: String,
    ): String {
        val output = mutableListOf("[client]", "name=$nickname", "host=$host", "port=$port")
        val otherSections = mutableListOf<String>()
        var inClientSection = false
        for (line in lines) {
            val trimmed = line.trim()
            if (trimmed.startsWith("[") && trimmed.endsWith("]")) {
                inClientSection = trimmed.equals("[client]", ignoreCase = true)
                if (!inClientSection) otherSections.add(line)
            } else if (inClientSection) {
                if (trimmed.substringBefore('=').trim().lowercase() !in CLIENT_KEYS) {
                    output.add(line)
                }
            } else {
                otherSections.add(line)
            }
        }
        return (output + "" + otherSections).joinToString("\n", postfix = "\n")
    }

    private companion object {
        val HOST = Regex("[a-zA-Z0-9](?:[a-zA-Z0-9.-]*[a-zA-Z0-9])?")
        val NICKNAME = Regex("[A-Za-z0-9_.$@=()\\[\\]]{3,24}")
        val cacheLock = Any()
        val CLIENT_KEYS = setOf("name", "host", "port")
    }
}
