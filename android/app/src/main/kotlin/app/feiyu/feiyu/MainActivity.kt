package app.feiyu.feiyu

import android.content.ClipboardManager
import android.content.Context
import android.graphics.BitmapFactory
import android.net.Uri
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "feiyu/clipboard")
            .setMethodCallHandler { call, result ->
                if (call.method != "image") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                try {
                    result.success(readClipboardImage())
                } catch (e: Exception) {
                    result.error("clipboard", e.message, null)
                }
            }
    }

    /**
     * 剪贴板里如果是图，就把字节交回 Flutter。
     *
     * 截图在 Android 上一般是一个 content:// Uri（也有厂商塞 Bitmap 的），
     * 直链路和 Uri 都试一遍；顺带压到长边 1280，别让一张 4K 图
     * base64 之后把上下文撑爆——和选图那条路的上限保持一致。
     */
    private fun readClipboardImage(): ByteArray? {
        val cm = getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager
        val clip = cm.primaryClip ?: return null
        for (i in 0 until clip.itemCount) {
            val item = clip.getItemAt(i)
            val uri: Uri? = item.uri
            if (uri != null) {
                val raw = contentResolver.openInputStream(uri)?.use { it.readBytes() }
                if (raw != null) {
                    shrink(raw)?.let { return it }
                }
            }
            val bitmap = item.intent?.extras?.getParcelable<android.graphics.Bitmap>("bitmap")
            if (bitmap != null) {
                return compress(bitmap)
            }
        }
        return null
    }

    private fun shrink(raw: ByteArray): ByteArray? {
        val bitmap = BitmapFactory.decodeByteArray(raw, 0, raw.size) ?: return null
        return compress(bitmap)
    }

    private fun compress(src: android.graphics.Bitmap): ByteArray {
        val longest = maxOf(src.width, src.height)
        val bitmap = if (longest > 1280) {
            val scale = 1280f / longest
            android.graphics.Bitmap.createScaledBitmap(
                src,
                maxOf(1, (src.width * scale).toInt()),
                maxOf(1, (src.height * scale).toInt()),
                true,
            )
        } else {
            src
        }
        val out = ByteArrayOutputStream()
        bitmap.compress(android.graphics.Bitmap.CompressFormat.JPEG, 88, out)
        return out.toByteArray()
    }
}
