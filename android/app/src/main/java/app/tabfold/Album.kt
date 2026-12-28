package app.tabfold

import android.app.Activity
import android.app.Dialog
import android.content.ActivityNotFoundException
import android.content.ClipData
import android.content.ContentProvider
import android.content.ContentValues
import android.content.Context
import android.content.Intent
import android.database.Cursor
import android.database.MatrixCursor
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.ImageDecoder
import android.graphics.Paint
import android.graphics.Rect
import android.net.Uri
import android.os.Build
import android.os.ParcelFileDescriptor
import android.provider.MediaStore
import android.provider.OpenableColumns
import android.util.LruCache
import android.view.View
import android.widget.ImageView
import android.widget.LinearLayout
import java.io.File
import java.io.FileNotFoundException
import java.util.UUID
import java.util.concurrent.Executors

private const val CAMERA = 610
private const val PICK = 611
private const val GRANTS = Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION
private const val AUTHORITY = "app.tabfold.camera"
private val filename = Regex("[0-9a-f-]{36}\\.jpg")
private val images = Executors.newSingleThreadExecutor()

private fun Context.temporary(kind: String): File {
    val dir = File(cacheDir, kind)
    check(dir.isDirectory || dir.mkdirs()) { "Photo storage unavailable." }
    val expiry = System.currentTimeMillis() - 86_400_000
    dir.listFiles()?.filter { it.lastModified() < expiry }?.forEach { it.delete() }
    return File(dir, "${UUID.randomUUID()}.jpg")
}

private fun File.contentUri() = Uri.Builder().scheme("content").authority(AUTHORITY)
    .appendPath(parentFile!!.name).appendPath(name).build()

/** URI grants can reach individual disposable files only. Never expose a ledger or album path. */
class CameraProvider : ContentProvider() {
    override fun onCreate() = true

    private fun resolve(uri: Uri): File {
        val parts = uri.pathSegments
        if (uri.authority != AUTHORITY || parts.size != 2 || parts[0] !in setOf("capture", "shared") ||
            !filename.matches(parts[1])) throw FileNotFoundException()
        val file = File(File(requireNotNull(context).cacheDir, parts[0]), parts[1])
        if (!file.isFile || file.contentUri() != uri) throw FileNotFoundException()
        return file
    }

    override fun openFile(uri: Uri, mode: String): ParcelFileDescriptor {
        val file = resolve(uri)
        if (mode != "r" && file.parentFile?.name != "capture") throw FileNotFoundException()
        return ParcelFileDescriptor.open(file, ParcelFileDescriptor.parseMode(mode))
    }

    override fun getType(uri: Uri) = "image/jpeg"
    override fun query(uri: Uri, projection: Array<out String>?, selection: String?,
                       selectionArgs: Array<out String>?, sortOrder: String?): Cursor {
        val file = resolve(uri)
        val columns = listOf(OpenableColumns.DISPLAY_NAME, OpenableColumns.SIZE)
        val names = projection?.filter { it in columns } ?: columns
        return MatrixCursor(names.toTypedArray(), 1).apply {
            addRow(names.map { if (it == OpenableColumns.SIZE) file.length() else "edensplit.jpg" })
        }
    }
    override fun insert(uri: Uri, values: ContentValues?): Uri? = null
    override fun update(uri: Uri, values: ContentValues?, selection: String?, selectionArgs: Array<out String>?) = 0
    override fun delete(uri: Uri, selection: String?, selectionArgs: Array<out String>?) = 0
}

class PhotoState {
    internal var pending: Selection? = null
    internal val thumbs = object : LruCache<String, Bitmap>(12 * 1024 * 1024) {
        override fun sizeOf(key: String, value: Bitmap) = value.allocationByteCount
    }
}

internal class Selection(
    val group: Group?, val entry: Entry?, val receipt: ((File) -> Unit)?, val camera: File?
) {
    val multiple get() = group != null && entry == null
}

private fun Context.folder(g: Group) = File(noBackupFilesDir, "albums/${UUID.fromString(g.id)}")
private fun Context.receiptFile(g: Group, e: Entry) = File(folder(g), "${UUID.fromString(e.id)}.jpg")

fun MainActivity.removeAlbum(g: Group) {
    folder(g).deleteRecursively()
    photos.thumbs.evictAll()
}

fun MainActivity.addPhoto(g: Group, entry: Entry? = null) {
    if (!g.archived) chooseSource(g, entry, null)
}

fun MainActivity.pickReceipt(done: (File) -> Unit) = chooseSource(null, null, done)

private fun MainActivity.chooseSource(g: Group?, entry: Entry?, done: ((File) -> Unit)?) {
    choose(if (g != null && entry == null) "Add photo" else "Receipt",
        listOf("Take photo", "Choose from library")) { index ->
        if (photos.pending != null) return@choose
        try {
            val camera = if (index == 0) temporary("capture").apply { check(createNewFile()) } else null
            val request = Selection(g, entry, done, camera)
            photos.pending = request
            if (camera != null) {
                val uri = camera.contentUri()
                startActivityForResult(Intent(MediaStore.ACTION_IMAGE_CAPTURE).apply {
                    putExtra(MediaStore.EXTRA_OUTPUT, uri)
                    clipData = ClipData.newRawUri("Photo", uri)
                    addFlags(GRANTS)
                }, CAMERA)
            } else {
                val intent = if (Build.VERSION.SDK_INT >= 33) {
                    Intent(MediaStore.ACTION_PICK_IMAGES).apply {
                        if (request.multiple) putExtra(MediaStore.EXTRA_PICK_IMAGES_MAX, 12)
                    }
                } else {
                    Intent(Intent.ACTION_OPEN_DOCUMENT).addCategory(Intent.CATEGORY_OPENABLE)
                        .putExtra(Intent.EXTRA_ALLOW_MULTIPLE, request.multiple)
                }
                startActivityForResult(intent.setType("image/*"), PICK)
            }
        } catch (failure: Exception) {
            photos.pending?.camera?.delete()
            photos.pending = null
            toast(if (failure is ActivityNotFoundException) "No compatible app available." else "Couldn’t open the camera or photo library.")
        }
    }
}

fun MainActivity.photoResult(request: Int, result: Int, data: Intent?) {
    if (request != CAMERA && request != PICK) return
    val selection = photos.pending ?: return
    val camera = selection.camera
    if ((camera != null) != (request == CAMERA)) return
    photos.pending = null
    camera?.let { revokeUriPermission(it.contentUri(), GRANTS) }
    if (result != Activity.RESULT_OK) {
        camera?.delete()
        return
    }
    val uris = if (camera != null) listOf(camera.contentUri()) else {
        val clip = data?.clipData
        if (clip == null) listOfNotNull(data?.data) else
            (0 until minOf(clip.itemCount, 12)).mapNotNull { clip.getItemAt(it).uri }
    }
    task({
        try {
            require(uris.isNotEmpty()) { "No photo was selected." }
            var receipt: File? = null
            for (uri in uris.take(if (selection.multiple) 12 else 1)) {
                require(uri.scheme == "content" && (camera != null || uri.authority != AUTHORITY)) { "Invalid photo." }
                val source = if (camera != null) ImageDecoder.createSource(camera)
                             else ImageDecoder.createSource(contentResolver, uri)
                val staged = temporary("staged")
                try {
                    // Decode with orientation, then re-encode without location or camera metadata.
                    val bitmap = decodePhoto(source, 2400)
                    try {
                        staged.outputStream().use { check(bitmap.compress(Bitmap.CompressFormat.JPEG, 88, it)) }
                    } finally { bitmap.recycle() }
                    if (selection.group == null) receipt = staged
                    else savePhoto(selection.group, selection.entry, staged)
                } catch (failure: Exception) {
                    staged.delete()
                    throw failure
                }
            }
            receipt
        } finally { camera?.delete() }
    }) { staged ->
        if (staged == null) render() else selection.receipt?.invoke(staged)
    }
}

private fun decodePhoto(source: ImageDecoder.Source, limit: Int): Bitmap =
    ImageDecoder.decodeBitmap(source) { decoder, info, _ ->
        decoder.allocator = ImageDecoder.ALLOCATOR_SOFTWARE
        val size = info.size
        val max = maxOf(size.width, size.height)
        if (max > limit) decoder.setTargetSize(
            maxOf(1, (size.width.toLong() * limit / max).toInt()),
            maxOf(1, (size.height.toLong() * limit / max).toInt())
        )
    }

fun MainActivity.saveReceipt(g: Group, e: Entry, file: File) = savePhoto(g, e, file)

private fun MainActivity.savePhoto(g: Group, e: Entry?, file: File) {
    val dir = folder(g)
    val destination = if (e == null) File(dir, "${UUID.randomUUID()}.jpg") else receiptFile(g, e)
    check((dir.isDirectory || dir.mkdirs()) && file.renameTo(destination)) { "Couldn’t save this photo." }
    photos.thumbs.remove(destination.path)
}

fun MainActivity.album(body: LinearLayout, g: Group) {
    val files = folder(g).listFiles()?.filter { it.extension == "jpg" }?.sortedByDescending { it.lastModified() }.orEmpty()
    if (files.isEmpty()) {
        body.put(label("No photos yet", 20, 700, WHITE, true), top = 62)
        body.put(label("Keep receipts and memories together on this phone.", 15, 400, MUTED, true), top = 10)
    }
    for ((index, filesInRow) in files.chunked(3).withIndex()) {
        val line = row()
        repeat(3) { i ->
            val file = filesInRow.getOrNull(i)
            val tile = if (file == null) View(this) else Thumbnail(this, file).apply {
                background = shape(CARD, 16)
                clipToOutline = true
                contentDescription = "Open photo"
                tap { fullPhoto(file) { render() } }
            }
            line.put(tile, 0, weight = 1f, left = if (i > 0) 4 else 0)
        }
        body.put(line, top = if (index == 0) 22 else 4)
    }
}

// Draw only visible thumbnails. Holding a full album of ImageView drawables would defeat the cache.
private class Thumbnail(private val host: MainActivity, private val file: File) : View(host) {
    private var loading = false
    private var failed = false
    private val paint = Paint(Paint.FILTER_BITMAP_FLAG)
    private val crop = Rect()
    private val bounds = Rect()

    override fun onMeasure(widthMeasureSpec: Int, heightMeasureSpec: Int) {
        val side = MeasureSpec.getSize(widthMeasureSpec)
        setMeasuredDimension(side, side)
    }

    override fun onDraw(canvas: Canvas) {
        val bitmap = host.photos.thumbs.get(file.path)
        if (bitmap != null) {
            val side = minOf(bitmap.width, bitmap.height)
            val x = (bitmap.width - side) / 2
            val y = (bitmap.height - side) / 2
            crop.set(x, y, x + side, y + side)
            bounds.set(0, 0, width, height)
            canvas.drawBitmap(bitmap, crop, bounds, paint)
        } else if (!loading && !failed) {
            loading = true
            images.execute {
                val thumb = runCatching { decodePhoto(ImageDecoder.createSource(file), 420) }.getOrNull()
                post {
                    loading = false
                    failed = thumb == null
                    if (thumb != null) host.photos.thumbs.put(file.path, thumb)
                    invalidate()
                }
            }
        }
    }
}

fun MainActivity.receipts(body: LinearLayout, g: Group, e: Entry) {
    val file = receiptFile(g, e)
    if (!file.isFile) return
    val preview = photoView(file, 960)
    preview.background = shape(FIELD, 18)
    preview.clipToOutline = true
    preview.tap { fullPhoto(file) { body.removeView(preview); render() } }
    body.put(preview, h = 300, top = 18)
}

private fun MainActivity.photoView(file: File, pixels: Int) = ImageView(this).apply {
    scaleType = ImageView.ScaleType.FIT_CENTER
    contentDescription = "Group photo"
    images.execute {
        val image = runCatching { decodePhoto(ImageDecoder.createSource(file), pixels) }.getOrNull()
        post { if (image != null) setImageBitmap(image) else toast("Couldn’t open this photo.") }
    }
}

private fun MainActivity.fullPhoto(file: File, removed: () -> Unit) {
    val dialog = Dialog(this, android.R.style.Theme_Material_NoActionBar)
    val root = col().apply { setBackgroundColor(Color.BLACK) }
    insets(root)
    val bar = row()
    bar.put(label("×", 32, 400, WHITE, true).apply {
        contentDescription = "Close"
        tap { dialog.dismiss() }
    }, 56, 56)
    bar.put(View(this), 0, weight = 1f)
    bar.put(label("Share", 16, 600, BLUE, true).apply {
        tap {
            task({ file.copyTo(temporary("shared")).contentUri() }) { uri ->
                val intent = Intent(Intent.ACTION_SEND).apply {
                    type = "image/jpeg"
                    putExtra(Intent.EXTRA_STREAM, uri)
                    clipData = ClipData.newRawUri("Photo", uri)
                    addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                }
                startActivity(Intent.createChooser(intent, "Share photo"))
            }
        }
    }, 80, 56)
    bar.put(label("Remove", 16, 600, RED, true).apply {
        tap {
            confirm("Remove this copy from the group?", "The original in your photo library will stay there.") {
                if (file.delete()) {
                    photos.thumbs.remove(file.path)
                    dialog.dismiss()
                    removed()
                } else toast("Couldn’t remove this photo.")
            }
        }
    }, 96, 56)
    root.put(bar)
    root.put(photoView(file, 2400), MATCH, 0, 1f)
    dialog.setContentView(root)
    secure(dialog)
}
