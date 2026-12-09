package com.momentsdiary.moments

import android.Manifest
import android.app.Activity
import android.content.ContentResolver
import android.content.ContentUris
import android.content.ContentValues
import android.content.pm.PackageManager
import android.database.ContentObserver
import android.database.Cursor
import android.graphics.Bitmap
import android.media.MediaScannerConnection
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Environment
import android.os.Handler
import android.os.Looper
import android.provider.BaseColumns
import android.provider.MediaStore
import android.util.Size
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.io.File
import java.io.FileNotFoundException
import java.util.concurrent.CountDownLatch
import java.util.concurrent.Executors
import java.util.concurrent.RejectedExecutionException
import java.util.concurrent.TimeUnit

/**
 * The phone's gallery through MediaStore (spec 022): photos and videos are
 * referenced by their MediaStore `_ID`, not copied. [CHANNEL] reads the
 * permission state, scans rows in `_ID` order, lists every current id, loads
 * thumbnails and bytes, and saves app files into the gallery. [EVENTS] emits
 * `"changed"` (debounced 1 s) while Dart listens, so the app syncs again.
 *
 * Only images and videos are read; trashed items are left out (Android 11+
 * excludes them from a default query; older versions have no trash). Images
 * and videos are queried separately and merged by `_ID`, which both share.
 * All MediaStore work runs on a small background pool; results are posted on
 * the main thread. Call [dispose] when the activity is destroyed.
 */
class GalleryChannel(private val activity: Activity, messenger: BinaryMessenger) :
    MethodChannel.MethodCallHandler, EventChannel.StreamHandler {

    private val resolver: ContentResolver = activity.contentResolver
    private val io = Executors.newFixedThreadPool(3)
    private val main = Handler(Looper.getMainLooper())
    private val methods = MethodChannel(messenger, CHANNEL)
    private val changes = EventChannel(messenger, EVENTS)
    private var pendingPermission: MethodChannel.Result? = null
    private var sink: EventChannel.EventSink? = null
    private var observer: ContentObserver? = null
    private val emitChanged = Runnable { sink?.success("changed") }

    init {
        methods.setMethodCallHandler(this)
        changes.setStreamHandler(this)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        try {
            when (call.method) {
                "permissionState" -> result.success(permissionState())
                "requestPermission" -> requestPermission(result)
                "generation" -> background(result) { generation() }
                "scan" -> {
                    val afterId = call.long("afterId") ?: 0L
                    val limit = (call.long("limit") ?: 500L).toInt()
                    val sinceGeneration = call.long("sinceGeneration")
                    val sinceModified = call.long("sinceModified")
                    background(result) { scan(afterId, limit, sinceGeneration, sinceModified) }
                }
                "allIds" -> background(result) { allIds() }
                "thumbnail" -> {
                    val id = requireId(call)
                    val photo = isPhoto(call)
                    val px = (call.long("px") ?: 256L).toInt()
                    background(result) { thumbnail(id, photo, px) }
                }
                "readBytes" -> {
                    val id = requireId(call)
                    val photo = isPhoto(call)
                    background(result) { readBytes(id, photo) }
                }
                "contentUri" -> result.success(itemUri(requireId(call), isPhoto(call)).toString())
                "saveToGallery" -> {
                    val path = call.argument<String>("path")
                        ?: throw IllegalArgumentException("path is missing.")
                    val photo = isPhoto(call)
                    val name = call.argument<String>("name")
                        ?: throw IllegalArgumentException("name is missing.")
                    val mime = call.argument<String>("mime")
                    val relativePath = call.argument<String>("relativePath")
                        ?: throw IllegalArgumentException("relativePath is missing.")
                    background(result) { saveToGallery(path, photo, name, mime, relativePath) }
                }
                else -> result.notImplemented()
            }
        } catch (e: Exception) {
            result.error("gallery", e.message, null)
        }
    }

    // ---- Permissions -------------------------------------------------------

    private fun granted(permission: String): Boolean =
        activity.checkSelfPermission(permission) == PackageManager.PERMISSION_GRANTED

    /** `"full"`, `"partial"` or `"none"`. */
    private fun permissionState(): String {
        val sdk = Build.VERSION.SDK_INT
        return when {
            sdk >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE -> when {
                granted(Manifest.permission.READ_MEDIA_IMAGES) -> FULL
                granted(Manifest.permission.READ_MEDIA_VISUAL_USER_SELECTED) -> PARTIAL
                else -> NONE
            }
            sdk >= Build.VERSION_CODES.TIRAMISU -> {
                val images = granted(Manifest.permission.READ_MEDIA_IMAGES)
                val videos = granted(Manifest.permission.READ_MEDIA_VIDEO)
                when {
                    images && videos -> FULL
                    // Only one of the two: not the whole gallery, so no deletions.
                    images || videos -> PARTIAL
                    else -> NONE
                }
            }
            else -> if (granted(Manifest.permission.READ_EXTERNAL_STORAGE)) FULL else NONE
        }
    }

    private fun requestPermission(result: MethodChannel.Result) {
        if (permissionState() == FULL) {
            result.success(FULL)
            return
        }
        if (pendingPermission != null) {
            result.error("gallery", "A permission request is already open.", null)
            return
        }
        val sdk = Build.VERSION.SDK_INT
        val permissions = when {
            sdk >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE -> arrayOf(
                Manifest.permission.READ_MEDIA_IMAGES,
                Manifest.permission.READ_MEDIA_VIDEO,
                Manifest.permission.READ_MEDIA_VISUAL_USER_SELECTED,
            )
            sdk >= Build.VERSION_CODES.TIRAMISU -> arrayOf(
                Manifest.permission.READ_MEDIA_IMAGES,
                Manifest.permission.READ_MEDIA_VIDEO,
            )
            // Android 8-9 also need write access for saveToGallery; same dialog.
            sdk < Build.VERSION_CODES.Q -> arrayOf(
                Manifest.permission.READ_EXTERNAL_STORAGE,
                Manifest.permission.WRITE_EXTERNAL_STORAGE,
            )
            else -> arrayOf(Manifest.permission.READ_EXTERNAL_STORAGE)
        }
        pendingPermission = result
        try {
            activity.requestPermissions(permissions, REQUEST_PERMISSION)
        } catch (e: Exception) {
            pendingPermission = null
            result.error("gallery", e.message, null)
        }
    }

    /** Forwarded from the activity; true when the request was ours. */
    fun onRequestPermissionsResult(requestCode: Int): Boolean {
        if (requestCode != REQUEST_PERMISSION) return false
        val result = pendingPermission ?: return true
        pendingPermission = null
        result.success(permissionState())
        return true
    }

    // ---- Reading -----------------------------------------------------------

    private fun generation(): Long? =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            MediaStore.getGeneration(activity, MediaStore.VOLUME_EXTERNAL)
        } else {
            null
        }

    private fun scan(
        afterId: Long,
        limit: Int,
        sinceGeneration: Long?,
        sinceModified: Long?,
    ): List<Map<String, Any?>> {
        if (limit <= 0) return emptyList()
        val selection = StringBuilder("${BaseColumns._ID} > ?")
        val args = mutableListOf(afterId.toString())
        if (sinceGeneration != null && Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            selection.append(" AND ${MediaStore.MediaColumns.GENERATION_MODIFIED} > ?")
            args += sinceGeneration.toString()
        }
        if (sinceModified != null) {
            selection.append(" AND ${MediaStore.MediaColumns.DATE_MODIFIED} >= ?")
            args += sinceModified.toString()
        }
        val rows = ArrayList<Map<String, Any?>>()
        for (photo in arrayOf(true, false)) {
            query(collection(photo), rowProjection(), selection.toString(), args.toTypedArray(), limit)
                ?.use { cursor ->
                    // Android 8-10 may ignore QUERY_ARG_LIMIT: stop after limit rows.
                    var taken = 0
                    while (taken < limit && cursor.moveToNext()) {
                        rows += readRow(cursor, photo)
                        taken++
                    }
                }
        }
        rows.sortBy { it["id"] as Long }
        return if (rows.size > limit) rows.subList(0, limit).toList() else rows
    }

    private fun allIds(): LongArray {
        val ids = ArrayList<Long>()
        val projection = arrayOf(BaseColumns._ID)
        for (photo in arrayOf(true, false)) {
            query(collection(photo), projection, null, null, null)?.use { cursor ->
                while (cursor.moveToNext()) ids += cursor.getLong(0)
            }
        }
        ids.sort()
        return ids.toLongArray()
    }

    private fun thumbnail(id: Long, photo: Boolean, px: Int): ByteArray? {
        val size = px.coerceAtLeast(1)
        val loaded: Bitmap? = try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                resolver.loadThumbnail(itemUri(id, photo), Size(size, size), null)
            } else {
                legacyThumbnail(id, photo)
            }
        } catch (e: FileNotFoundException) {
            null // The item is gone.
        }
        val bitmap = loaded ?: return null
        val scaled = scaleDown(bitmap, size)
        return try {
            ByteArrayOutputStream().use { out ->
                scaled.compress(Bitmap.CompressFormat.JPEG, JPEG_QUALITY, out)
                out.toByteArray()
            }
        } finally {
            if (scaled !== bitmap) scaled.recycle()
            bitmap.recycle()
        }
    }

    @Suppress("DEPRECATION")
    private fun legacyThumbnail(id: Long, photo: Boolean): Bitmap? {
        if (!exists(id, photo)) return null
        return if (photo) {
            MediaStore.Images.Thumbnails.getThumbnail(
                resolver, id, MediaStore.Images.Thumbnails.MINI_KIND, null,
            )
        } else {
            MediaStore.Video.Thumbnails.getThumbnail(
                resolver, id, MediaStore.Video.Thumbnails.MINI_KIND, null,
            )
        }
    }

    /** Scales so the shorter side is [px] when it is larger; keeps the aspect. */
    private fun scaleDown(bitmap: Bitmap, px: Int): Bitmap {
        val shorter = minOf(bitmap.width, bitmap.height)
        if (shorter <= px) return bitmap
        val factor = px.toFloat() / shorter
        val width = (bitmap.width * factor).toInt().coerceAtLeast(1)
        val height = (bitmap.height * factor).toInt().coerceAtLeast(1)
        return Bitmap.createScaledBitmap(bitmap, width, height, true)
    }

    private fun readBytes(id: Long, photo: Boolean): ByteArray? = try {
        resolver.openInputStream(itemUri(id, photo))?.use { it.readBytes() }
    } catch (e: FileNotFoundException) {
        null
    }

    private fun exists(id: Long, photo: Boolean): Boolean =
        query(collection(photo), arrayOf(BaseColumns._ID), "${BaseColumns._ID} = ?",
            arrayOf(id.toString()), 1)?.use { it.moveToFirst() } ?: false

    private fun row(id: Long, photo: Boolean): Map<String, Any?>? =
        query(collection(photo), rowProjection(), "${BaseColumns._ID} = ?",
            arrayOf(id.toString()), 1)?.use { cursor ->
            if (cursor.moveToFirst()) readRow(cursor, photo) else null
        }

    // ---- Saving ------------------------------------------------------------

    private fun saveToGallery(
        path: String,
        photo: Boolean,
        name: String,
        mime: String?,
        relativePath: String,
    ): Map<String, Any?> {
        val source = File(path)
        if (!source.isFile) throw FileNotFoundException("The file to save does not exist.")
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            saveScoped(source, photo, name, mime, relativePath)
        } else {
            saveLegacy(source, photo, name, mime, relativePath)
        }
    }

    /** Android 10+: a pending MediaStore row, filled, then published. */
    private fun saveScoped(
        source: File,
        photo: Boolean,
        name: String,
        mime: String?,
        relativePath: String,
    ): Map<String, Any?> {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) {
            throw IllegalStateException("Needs Android 10.")
        }
        val collection = if (photo) {
            MediaStore.Images.Media.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY)
        } else {
            MediaStore.Video.Media.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY)
        }
        val values = ContentValues().apply {
            put(MediaStore.MediaColumns.DISPLAY_NAME, name)
            if (mime != null) put(MediaStore.MediaColumns.MIME_TYPE, mime)
            put(MediaStore.MediaColumns.RELATIVE_PATH, relativePath)
            put(MediaStore.MediaColumns.IS_PENDING, 1)
        }
        val uri = resolver.insert(collection, values)
            ?: throw IllegalStateException("The gallery did not accept the file.")
        try {
            val output = resolver.openOutputStream(uri, "w")
                ?: throw IllegalStateException("The gallery file cannot be written.")
            output.use { out -> source.inputStream().use { it.copyTo(out) } }
            val publish = ContentValues().apply { put(MediaStore.MediaColumns.IS_PENDING, 0) }
            resolver.update(uri, publish, null, null)
        } catch (e: Exception) {
            runCatching { resolver.delete(uri, null, null) }
            throw e
        }
        val id = ContentUris.parseId(uri)
        return row(id, photo) ?: throw IllegalStateException("The saved item was not found.")
    }

    /** Android 8-9: a copy in the public directory, then the media scanner. */
    @Suppress("DEPRECATION")
    private fun saveLegacy(
        source: File,
        photo: Boolean,
        name: String,
        mime: String?,
        relativePath: String,
    ): Map<String, Any?> {
        val dir = Environment.getExternalStoragePublicDirectory(relativePath.trim('/'))
        if (!dir.isDirectory && !dir.mkdirs()) {
            throw IllegalStateException("The gallery folder cannot be created.")
        }
        val target = uniqueFile(dir, name)
        try {
            source.inputStream().use { input -> target.outputStream().use { input.copyTo(it) } }
        } catch (e: Exception) {
            target.delete()
            throw e
        }
        val latch = CountDownLatch(1)
        var scanned: Uri? = null
        MediaScannerConnection.scanFile(
            activity.applicationContext,
            arrayOf(target.absolutePath),
            arrayOf(mime),
        ) { _, uri ->
            scanned = uri
            latch.countDown()
        }
        if (!latch.await(SCAN_TIMEOUT_SECONDS, TimeUnit.SECONDS)) {
            throw IllegalStateException("The media scanner did not answer.")
        }
        val uri = scanned ?: throw IllegalStateException("The media scanner did not add the file.")
        val id = ContentUris.parseId(uri)
        return row(id, photo) ?: throw IllegalStateException("The saved item was not found.")
    }

    private fun uniqueFile(dir: File, name: String): File {
        var file = File(dir, name)
        if (!file.exists()) return file
        val dot = name.lastIndexOf('.')
        val base = if (dot > 0) name.substring(0, dot) else name
        val extension = if (dot > 0) name.substring(dot) else ""
        var n = 1
        while (file.exists()) {
            file = File(dir, "$base ($n)$extension")
            n++
        }
        return file
    }

    // ---- Changes -----------------------------------------------------------

    override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
        sink = events
        if (observer != null) return
        val created = object : ContentObserver(main) {
            override fun onChange(selfChange: Boolean) {
                main.removeCallbacks(emitChanged)
                main.postDelayed(emitChanged, DEBOUNCE_MS)
            }
        }
        resolver.registerContentObserver(MediaStore.Images.Media.EXTERNAL_CONTENT_URI, true, created)
        resolver.registerContentObserver(MediaStore.Video.Media.EXTERNAL_CONTENT_URI, true, created)
        observer = created
    }

    override fun onCancel(arguments: Any?) {
        stopObserving()
        sink = null
    }

    private fun stopObserving() {
        main.removeCallbacks(emitChanged)
        observer?.let { resolver.unregisterContentObserver(it) }
        observer = null
    }

    /** Unregisters the channels and observers and stops the background pool. */
    fun dispose() {
        stopObserving()
        sink = null
        pendingPermission?.let { result ->
            pendingPermission = null
            result.success(permissionState())
        }
        methods.setMethodCallHandler(null)
        changes.setStreamHandler(null)
        io.shutdown()
    }

    // ---- Helpers -----------------------------------------------------------

    private fun collection(photo: Boolean): Uri =
        if (photo) MediaStore.Images.Media.EXTERNAL_CONTENT_URI
        else MediaStore.Video.Media.EXTERNAL_CONTENT_URI

    private fun itemUri(id: Long, photo: Boolean): Uri =
        ContentUris.withAppendedId(collection(photo), id)

    private fun rowProjection(): Array<String> {
        val columns = mutableListOf(
            BaseColumns._ID,
            MediaStore.MediaColumns.MIME_TYPE,
            MediaStore.MediaColumns.DISPLAY_NAME,
            // Same column name in Images and Video, available since API 1.
            MediaStore.Images.ImageColumns.BUCKET_DISPLAY_NAME,
            MediaStore.Images.ImageColumns.DATE_TAKEN,
            MediaStore.MediaColumns.DATE_ADDED,
            MediaStore.MediaColumns.DATE_MODIFIED,
            MediaStore.MediaColumns.SIZE,
        )
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            columns += MediaStore.MediaColumns.RELATIVE_PATH
        }
        return columns.toTypedArray()
    }

    private fun readRow(cursor: Cursor, photo: Boolean): Map<String, Any?> {
        fun index(column: String) = cursor.getColumnIndexOrThrow(column)
        fun string(column: String): String? =
            index(column).let { if (cursor.isNull(it)) null else cursor.getString(it) }
        fun long(column: String): Long? =
            index(column).let { if (cursor.isNull(it)) null else cursor.getLong(it) }

        val taken = long(MediaStore.Images.ImageColumns.DATE_TAKEN)?.takeIf { it > 0 }
        val added = long(MediaStore.MediaColumns.DATE_ADDED) ?: 0L
        val relativePath = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            string(MediaStore.MediaColumns.RELATIVE_PATH)
        } else {
            null
        }
        return mapOf(
            "id" to cursor.getLong(index(BaseColumns._ID)),
            "type" to if (photo) "photo" else "video",
            "mime" to string(MediaStore.MediaColumns.MIME_TYPE),
            "name" to string(MediaStore.MediaColumns.DISPLAY_NAME),
            "album" to string(MediaStore.Images.ImageColumns.BUCKET_DISPLAY_NAME),
            "relativePath" to relativePath,
            "takenAt" to (taken ?: added * 1000L),
            "modified" to (long(MediaStore.MediaColumns.DATE_MODIFIED) ?: 0L),
            "size" to (long(MediaStore.MediaColumns.SIZE) ?: 0L),
        )
    }

    /**
     * A MediaStore query with Bundle arguments, ordered by `_ID` ascending.
     * The limit goes in QUERY_ARG_LIMIT, never in the sort order (Android 11+
     * rejects that).
     */
    private fun query(
        uri: Uri,
        projection: Array<String>,
        selection: String?,
        selectionArgs: Array<String>?,
        limit: Int?,
    ): Cursor? {
        val args = Bundle().apply {
            if (selection != null) putString(ContentResolver.QUERY_ARG_SQL_SELECTION, selection)
            if (selectionArgs != null) {
                putStringArray(ContentResolver.QUERY_ARG_SQL_SELECTION_ARGS, selectionArgs)
            }
            putString(ContentResolver.QUERY_ARG_SQL_SORT_ORDER, "${BaseColumns._ID} ASC")
            if (limit != null) putInt(ContentResolver.QUERY_ARG_LIMIT, limit)
        }
        return resolver.query(uri, projection, args, null)
    }

    private fun MethodCall.long(key: String): Long? = (argument<Any>(key) as? Number)?.toLong()

    private fun requireId(call: MethodCall): Long =
        call.long("id") ?: throw IllegalArgumentException("id is missing.")

    private fun isPhoto(call: MethodCall): Boolean = when (call.argument<String>("type")) {
        "photo" -> true
        "video" -> false
        else -> throw IllegalArgumentException("type must be \"photo\" or \"video\".")
    }

    private fun background(result: MethodChannel.Result, work: () -> Any?) {
        try {
            io.execute {
                try {
                    val value = work()
                    main.post { result.success(value) }
                } catch (e: Exception) {
                    main.post { result.error("gallery", e.message ?: e.toString(), null) }
                }
            }
        } catch (e: RejectedExecutionException) {
            result.error("gallery", "The gallery channel is closed.", null)
        }
    }

    companion object {
        private const val CHANNEL = "moments/gallery"
        private const val EVENTS = "moments/gallery/changes"
        private const val REQUEST_PERMISSION = 4201
        private const val FULL = "full"
        private const val PARTIAL = "partial"
        private const val NONE = "none"
        private const val JPEG_QUALITY = 85
        private const val DEBOUNCE_MS = 1000L
        private const val SCAN_TIMEOUT_SECONDS = 15L
    }
}
