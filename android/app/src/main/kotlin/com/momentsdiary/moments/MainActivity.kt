package com.momentsdiary.moments

import android.app.Activity
import android.content.Intent
import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.os.StatFs
import android.provider.DocumentsContract
import android.provider.OpenableColumns
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.InputStream
import java.io.OutputStream
import java.util.concurrent.Executors

/**
 * Backup documents through the Storage Access Framework (spec 020): the user
 * picks where a backup is saved and which backup is restored. Bytes stream
 * through [CHANNEL] in chunks, so no temporary copy of a large backup is made.
 * All stream work runs on one background thread.
 *
 * The phone's gallery (spec 022) is served by [GalleryChannel].
 */
class MainActivity : FlutterActivity() {
    private val io = Executors.newSingleThreadExecutor()
    private val main = Handler(Looper.getMainLooper())
    private val outputs = HashMap<Int, OutputStream>()
    private val inputs = HashMap<Int, InputStream>()
    private var nextHandle = 1
    private var pending: MethodChannel.Result? = null
    private var gallery: GalleryChannel? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
            .setMethodCallHandler { call, result -> onCall(call, result) }
        gallery?.dispose()
        gallery = GalleryChannel(this, flutterEngine.dartExecutor.binaryMessenger)
    }

    private fun onCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "create" -> pick(result, REQUEST_CREATE, Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                addCategory(Intent.CATEGORY_OPENABLE)
                type = "application/octet-stream"
                putExtra(Intent.EXTRA_TITLE, call.argument<String>("name"))
            })
            "open" -> pick(result, REQUEST_OPEN, Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                addCategory(Intent.CATEGORY_OPENABLE)
                type = "*/*"
            })
            "info" -> background(result) { info(uri(call)) }
            "openWrite" -> background(result) {
                val stream = contentResolver.openOutputStream(uri(call), "w")
                    ?: throw IllegalStateException("The file cannot be written.")
                register(outputs, stream)
            }
            "write" -> background(result) {
                val stream = outputs[handle(call)] ?: throw IllegalStateException("Closed")
                stream.write(call.argument<ByteArray>("bytes")!!)
                null
            }
            "closeWrite" -> background(result) {
                outputs.remove(handle(call))?.close()
                null
            }
            "openRead" -> background(result) {
                val stream = contentResolver.openInputStream(uri(call))
                    ?: throw IllegalStateException("The file cannot be read.")
                register(inputs, stream)
            }
            "read" -> background(result) {
                val stream = inputs[handle(call)] ?: throw IllegalStateException("Closed")
                readUpTo(stream, call.argument<Int>("max")!!)
            }
            "closeRead" -> background(result) {
                inputs.remove(handle(call))?.close()
                null
            }
            "delete" -> background(result) {
                try {
                    DocumentsContract.deleteDocument(contentResolver, uri(call))
                } catch (e: Exception) {
                    false
                }
            }
            "freeBytes" -> result.success(StatFs(filesDir.path).availableBytes)
            else -> result.notImplemented()
        }
    }

    private fun uri(call: MethodCall): Uri = Uri.parse(call.argument<String>("uri")!!)

    private fun handle(call: MethodCall): Int = call.argument<Int>("handle")!!

    private fun <T> register(map: HashMap<Int, T>, stream: T): Int {
        val handle = nextHandle++
        map[handle] = stream
        return handle
    }

    private fun readUpTo(stream: InputStream, max: Int): ByteArray {
        val buffer = ByteArray(max)
        var filled = 0
        while (filled < max) {
            val n = stream.read(buffer, filled, max - filled)
            if (n < 0) break
            filled += n
        }
        return if (filled == max) buffer else buffer.copyOf(filled)
    }

    private fun info(uri: Uri): Map<String, Any?>? {
        val columns = arrayOf(OpenableColumns.DISPLAY_NAME, OpenableColumns.SIZE)
        contentResolver.query(uri, columns, null, null, null)?.use { cursor ->
            if (!cursor.moveToFirst()) return null
            return mapOf(
                "name" to cursor.getString(0),
                "size" to if (cursor.isNull(1)) null else cursor.getLong(1),
            )
        }
        return null
    }

    private fun background(result: MethodChannel.Result, work: () -> Any?) {
        io.execute {
            try {
                val value = work()
                main.post { result.success(value) }
            } catch (e: Exception) {
                main.post { result.error("io", e.message, null) }
            }
        }
    }

    private fun pick(result: MethodChannel.Result, request: Int, intent: Intent) {
        if (pending != null) {
            result.error("busy", "A file picker is already open.", null)
            return
        }
        pending = result
        try {
            startActivityForResult(intent, request)
        } catch (e: Exception) {
            pending = null
            result.error("no_picker", e.message, null)
        }
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode != REQUEST_CREATE && requestCode != REQUEST_OPEN) {
            super.onActivityResult(requestCode, resultCode, data)
            return
        }
        val result = pending ?: return
        pending = null
        val uri = if (resultCode == Activity.RESULT_OK) data?.data else null
        result.success(uri?.toString())
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        gallery?.onRequestPermissionsResult(requestCode)
    }

    override fun onDestroy() {
        gallery?.dispose()
        gallery = null
        io.execute {
            outputs.values.forEach { runCatching { it.close() } }
            inputs.values.forEach { runCatching { it.close() } }
            outputs.clear()
            inputs.clear()
        }
        io.shutdown()
        super.onDestroy()
    }

    companion object {
        private const val CHANNEL = "moments/backup_documents"
        private const val REQUEST_CREATE = 4101
        private const val REQUEST_OPEN = 4102
    }
}
