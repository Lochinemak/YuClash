package com.follow.clash.common

import android.app.ActivityManager
import android.app.Application
import android.app.ApplicationExitInfo
import android.os.Build
import android.util.Log
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import java.io.File

object GlobalState : CoroutineScope by CoroutineScope(SupervisorJob() + Dispatchers.Default) {
    const val NOTIFICATION_CHANNEL = "FlClash"
    const val NOTIFICATION_ID = 1
    private const val ANY_PID = 0
    private const val EVERY_EXIT_RECORD = 0
    private const val CRASH_FILE = "last_uncaught_crash.txt"
    private const val MAX_TRACE_BYTES = 128 * 1024
    private const val MAX_TRACE_CHARS = 3500

    val packageName: String
        get() = application.packageName

    val receiveBroadcastPermission: String
        get() = "$packageName.permission.RECEIVE_BROADCASTS"

    val application: Application
        get() = checkNotNull(appInstance) { "GlobalState is not initialized" }

    @Volatile
    private var appInstance: Application? = null

    fun init(application: Application) {
        appInstance = application
    }

    fun installCrashRecorder() {
        val previous = Thread.getDefaultUncaughtExceptionHandler()
        Thread.setDefaultUncaughtExceptionHandler { thread, error ->
            runCatching {
                val report = "thread=${thread.name}\n${error.stackTraceToString()}"
                    .take(MAX_TRACE_CHARS)
                File(application.filesDir, CRASH_FILE).writeText(report)
            }
            previous?.uncaughtException(thread, error)
        }
    }

    fun log(text: String) {
        Log.d("FlClash", text)
    }

    fun lastExitInfo(): Map<String, Any?>? {
        val javaCrash = consumeCrashFile()
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.R) {
            return javaCrash?.let {
                mapOf(
                    "reason" to 4,
                    "timestamp" to System.currentTimeMillis(),
                    "description" to "uncaught exception",
                    "javaCrash" to it,
                )
            }
        }
        val manager = application.getSystemService(ActivityManager::class.java) ?: return null
        val info = runCatching {
            manager.getHistoricalProcessExitReasons(
                application.packageName,
                ANY_PID,
                EVERY_EXIT_RECORD,
            )
        }.getOrNull()?.firstOrNull { it.processName == application.packageName } ?: return null
        val trace = readExitTrace(info)
        return buildMap {
            put("reason", info.reason)
            put("status", info.status)
            put("timestamp", info.timestamp)
            put("description", info.description)
            put("pss", info.pss)
            put("rss", info.rss)
            if (!trace.isNullOrEmpty()) put("trace", trace)
            if (!javaCrash.isNullOrEmpty()) put("javaCrash", javaCrash)
        }
    }

    private fun consumeCrashFile(): String? {
        val file = File(application.filesDir, CRASH_FILE)
        if (!file.isFile) return null
        return runCatching {
            val text = file.readText().trim().take(MAX_TRACE_CHARS)
            file.delete()
            text.ifEmpty { null }
        }.getOrNull()
    }

    private fun readExitTrace(info: ApplicationExitInfo): String? {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.R) return null
        val raw = runCatching {
            info.traceInputStream?.use { stream ->
                val buf = ByteArray(MAX_TRACE_BYTES)
                var total = 0
                while (total < buf.size) {
                    val read = stream.read(buf, total, buf.size - total)
                    if (read <= 0) break
                    total += read
                }
                buf.copyOf(total)
            }
        }.getOrNull() ?: return null
        if (raw.isEmpty()) return null
        if (info.reason != ApplicationExitInfo.REASON_CRASH_NATIVE) {
            return raw.decodeToString().trim().take(MAX_TRACE_CHARS).ifEmpty { null }
        }
        return extractPrintableTokens(raw).take(MAX_TRACE_CHARS).ifEmpty { null }
    }

    private fun extractPrintableTokens(bytes: ByteArray): String {
        val tokens = ArrayList<String>()
        val current = StringBuilder()
        for (b in bytes) {
            val ch = b.toInt() and 0xff
            if (ch in 0x20..0x7e) {
                current.append(ch.toChar())
            } else {
                if (current.length >= 4) {
                    tokens.add(current.toString())
                }
                current.setLength(0)
            }
        }
        if (current.length >= 4) {
            tokens.add(current.toString())
        }
        val interesting = tokens.filter { token ->
            token.contains(".so") ||
                token.contains("SIG") ||
                token.contains("concord") ||
                token.contains("weft") ||
                token.contains("tsubasa") ||
                token.contains("clash") ||
                token.contains("abort", ignoreCase = true) ||
                token.contains("fatal", ignoreCase = true) ||
                token.contains("panic", ignoreCase = true) ||
                token.contains("runtime.") ||
                token.contains("JNI") ||
                token.contains("art::") ||
                token.contains("SEGV") ||
                token.contains("ABRT") ||
                token.contains("ILL") ||
                token.contains("BUS") ||
                token.contains("SYS") ||
                token.startsWith("cw_") ||
                token.startsWith("com.yucloud") ||
                token.startsWith("com.follow")
        }
        val selected = if (interesting.isNotEmpty()) interesting.distinct() else tokens.distinct()
        return selected.joinToString(" | ")
    }
}
