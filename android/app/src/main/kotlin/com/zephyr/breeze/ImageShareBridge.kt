package com.zephyr.breeze

import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.UUID
import java.util.concurrent.Executors

/** 将临时 content URI 复制到受控缓存；Flutter 完成初始化后消费。 */
class ImageShareBridge(private val context: Context, messenger: BinaryMessenger) {
    private val channel = MethodChannel(messenger, "com.zephyr.breeze/image_share")
    private val worker = Executors.newSingleThreadExecutor()
    private val main = Handler(Looper.getMainLooper())
    private val cacheRoot = File(context.cacheDir, "soutu-shares")
    private var pending: Map<String, String>? = null
    private var generation = 0
    private var closed = false

    init {
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "consume" -> { val value = pending; pending = null; result.success(value) }
                "release" -> {
                    val path = call.arguments as? String
                    if (path != null) runCatching {
                        val file = File(path).canonicalFile
                        if (file.parentFile == cacheRoot.canonicalFile) file.delete()
                    }
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    @Suppress("DEPRECATION")
    fun handle(intent: Intent?) {
        if (intent == null || intent.action !in listOf(Intent.ACTION_SEND, Intent.ACTION_SEND_MULTIPLE)) return
        val multiple = intent.action == Intent.ACTION_SEND_MULTIPLE || (intent.clipData?.itemCount ?: 0) > 1
        intent.action = null // Activity 重建时不重复上传。
        val current = ++generation
        if (multiple || intent.type?.startsWith("image/") != true) {
            publish(mapOf("error" to "每次请只分享一张 JPEG、PNG 或 WebP 图片。"))
            return
        }
        val streamUri = if (Build.VERSION.SDK_INT >= 33) intent.getParcelableExtra(Intent.EXTRA_STREAM, Uri::class.java)
            else intent.getParcelableExtra<Uri>(Intent.EXTRA_STREAM)
        val uri = streamUri ?: intent.clipData?.let { if (it.itemCount == 1) it.getItemAt(0).uri else null } ?: intent.data
        if (uri?.scheme != "content") {
            publish(mapOf("error" to "无法读取分享图片，请使用系统相册分享。")); return
        }
        worker.execute {
            var copied: File? = null
            try {
                cacheRoot.mkdirs()
                cacheRoot.listFiles()?.filter { System.currentTimeMillis() - it.lastModified() > 86400000 }?.forEach { it.delete() }
                val destination = File(cacheRoot, UUID.randomUUID().toString())
                copied = destination
                context.contentResolver.openInputStream(uri)?.use { input ->
                    destination.outputStream().use { output ->
                        val buffer = ByteArray(65536)
                        var total = 0L
                        while (true) {
                            val size = input.read(buffer)
                            if (size < 0) break
                            total += size
                            require(total <= 25L * 1024 * 1024) { "图片超过 25 MiB" }
                            output.write(buffer, 0, size)
                        }
                    }
                } ?: error("无法读取图片")
                main.post {
                    if (!closed && current == generation) publish(mapOf("path" to destination.path)) else destination.delete()
                }
            } catch (_: Exception) {
                copied?.delete()
                main.post { if (!closed && current == generation) publish(mapOf("error" to "无法读取图片，可能超过 25 MiB 或分享权限已过期。")) }
            }
        }
    }

    private fun publish(value: Map<String, String>) {
        pending?.get("path")?.let { File(it).delete() }
        pending = value
        channel.invokeMethod("imageShared", null)
    }

    fun close() {
        closed = true
        generation++
        pending?.get("path")?.let { File(it).delete() }
        pending = null
        worker.shutdown()
        channel.setMethodCallHandler(null)
    }
}
