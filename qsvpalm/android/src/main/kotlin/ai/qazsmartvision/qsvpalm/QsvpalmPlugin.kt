package ai.qazsmartvision.qsvpalm

import ai.qazsmartvision.palmsdk.Palm
import ai.qazsmartvision.palmsdk.PalmException
import ai.qazsmartvision.palmsdk.PalmTemplate
import ai.qazsmartvision.palmsdk.QsvPalm
import ai.qazsmartvision.palmsdk.YuvFrame
import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.ImageDecoder
import android.graphics.Matrix
import android.os.Build
import android.os.Handler
import android.os.Looper
import androidx.exifinterface.media.ExifInterface
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.io.File
import java.io.IOException
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors
import kotlin.math.max
import kotlin.math.roundToInt

/**
 * Flutter bridge to the Palm SDK (AAR). Images and the palms detected in them stay on this side;
 * Dart refers to them by ID. SDK calls run on one background thread.
 */
class QsvpalmPlugin : FlutterPlugin, MethodChannel.MethodCallHandler {
    private lateinit var channel: MethodChannel
    private lateinit var context: Context
    private val worker: ExecutorService = Executors.newSingleThreadExecutor()
    private val main = Handler(Looper.getMainLooper())

    // Used only on the worker.
    private var engine: QsvPalm? = null
    private var nextId = 1
    private val images = HashMap<Int, ImageRecord>()

    private class ImageRecord(val bitmap: Bitmap) {
        var palm: Palm? = null
    }

    private class CallError(val code: String, message: String) : Exception(message)

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        context = binding.applicationContext
        channel = MethodChannel(binding.binaryMessenger, "ai.qazsmartvision.qsvpalm")
        channel.setMethodCallHandler(this)
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        channel.setMethodCallHandler(null)
        worker.execute {
            engine?.close()
            engine = null
            images.values.forEach { it.bitmap.recycle() }
            images.clear()
        }
        worker.shutdown()
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        worker.execute {
            try {
                if (call.method !in METHODS) {
                    main.post { result.notImplemented() }
                    return@execute
                }
                val value = handle(call)
                main.post { result.success(value) }
            } catch (error: PalmException) {
                main.post { result.error(codeName(error.code), error.message, null) }
            } catch (error: CallError) {
                main.post { result.error(error.code, error.message, null) }
            } catch (error: IOException) {
                main.post { result.error("invalidImage", error.message ?: "The image could not be read.", null) }
            } catch (error: Exception) {
                main.post { result.error("unknown", error.message ?: error.toString(), null) }
            }
        }
    }

    private fun handle(call: MethodCall): Any? = when (call.method) {
        "applicationId" -> context.packageName
        "create" -> {
            if (engine == null) engine = QsvPalm.create(context, call.argument<String>("license") ?: "")
            null
        }
        "imageFromFile" -> {
            val path = call.argument<String>("path") ?: throw CallError("invalidImage", "No path.")
            add(Images.decode(File(path).readBytes(), call.int("maxEdge")))
        }
        "imageFromFrame" -> add(frame(call))
        "imageDispose" -> {
            images.remove(call.int("image"))?.bitmap?.recycle()
            null
        }
        "imageJpeg" -> Images.jpeg(image(call).bitmap, call.int("maxEdge"))
        "detect" -> {
            val record = image(call)
            val palm = sdk().detect(record.bitmap)
            record.palm = palm
            palm?.let {
                val box = it.bounds()
                mapOf("left" to box.left.toDouble(), "top" to box.top.toDouble(),
                    "right" to box.right.toDouble(), "bottom" to box.bottom.toDouble(),
                    "confidence" to it.confidence.toDouble(), "usable" to it.isUsable)
            }
        }
        "sharpness" -> {
            val record = image(call)
            sdk().sharpness(record.bitmap, palm(record)).toDouble()
        }
        "extractTemplate" -> {
            val record = image(call)
            sdk().extractTemplate(record.bitmap, palm(record)).toByteArray()
        }
        "scores" -> {
            val probe = PalmTemplate.fromByteArray(call.argument<ByteArray>("probe")!!)
            call.argument<List<ByteArray>>("templates")!!
                .map { PalmTemplate.verify(probe, PalmTemplate.fromByteArray(it)).toDouble() }
        }
        else -> null
    }

    private fun add(bitmap: Bitmap): Map<String, Int> {
        val id = nextId++
        images[id] = ImageRecord(bitmap)
        return mapOf("id" to id, "width" to bitmap.width, "height" to bitmap.height)
    }

    private fun sdk(): QsvPalm = engine ?: throw CallError("closed", "QsvPalm was not created.")

    private fun image(call: MethodCall): ImageRecord =
        images[call.int("image")] ?: throw CallError("closed", "This PalmImage was disposed.")

    private fun palm(record: ImageRecord): Palm =
        record.palm ?: throw CallError("invalidImage", "No palm was detected in this image.")

    /** Converts a YUV 4:2:0 camera frame to an upright bitmap with the SDK's converter. */
    private fun frame(call: MethodCall): Bitmap {
        val planes = call.argument<List<Map<String, Any>>>("planes")
        if (planes == null || planes.size < 3) throw CallError("invalidImage", "A YUV frame needs three planes.")
        fun bytes(i: Int) = planes[i]["bytes"] as ByteArray
        fun row(i: Int) = (planes[i]["rowStride"] as Number).toInt()
        fun pixel(i: Int) = (planes[i]["pixelStride"] as Number?)?.toInt() ?: 1
        return YuvFrame(call.int("width"), call.int("height"), bytes(0), row(0),
            bytes(1), row(1), pixel(1), bytes(2), row(2), pixel(2))
            .toBitmap(call.int("rotation"))
    }

    private fun MethodCall.int(key: String): Int = (argument<Number>(key) ?: 0).toInt()

    private companion object {
        val METHODS = setOf("applicationId", "create", "imageFromFile", "imageFromFrame", "imageDispose",
            "imageJpeg", "detect", "sharpness", "extractTemplate", "scores")

        /** LICENSE_APP_MISMATCH -> licenseAppMismatch, matching Dart. */
        fun codeName(code: PalmException.Code): String {
            val parts = code.name.lowercase().split('_')
            return parts.first() + parts.drop(1).joinToString("") { it.replaceFirstChar(Char::uppercaseChar) }
        }
    }
}

internal object Images {
    /** Decodes an upright software bitmap no larger than maxEdge on its longest side. */
    fun decode(bytes: ByteArray, maxEdge: Int): Bitmap {
        val decoded = if (Build.VERSION.SDK_INT >= 28) {
            val source = ImageDecoder.createSource(java.nio.ByteBuffer.wrap(bytes))
            ImageDecoder.decodeBitmap(source) { decoder, info, _ ->
                decoder.allocator = ImageDecoder.ALLOCATOR_SOFTWARE
                val edge = max(info.size.width, info.size.height)
                if (maxEdge > 0 && edge > maxEdge) {
                    val scale = maxEdge.toFloat() / edge
                    decoder.setTargetSize(max(1, (info.size.width * scale).roundToInt()),
                        max(1, (info.size.height * scale).roundToInt()))
                }
            }
        } else {
            decodeLegacy(bytes, maxEdge)
        }
        return if (decoded.config == Bitmap.Config.ARGB_8888) decoded
            else decoded.copy(Bitmap.Config.ARGB_8888, false).also { decoded.recycle() }
    }

    /** Android 7 to 8.1: BitmapFactory, then the EXIF orientation and the size limit. */
    private fun decodeLegacy(bytes: ByteArray, maxEdge: Int): Bitmap {
        val image = BitmapFactory.decodeByteArray(bytes, 0, bytes.size)
            ?: throw IOException("The image could not be decoded.")
        val transform = Matrix()
        when (ExifInterface(bytes.inputStream()).getAttributeInt(ExifInterface.TAG_ORIENTATION, 1)) {
            ExifInterface.ORIENTATION_FLIP_HORIZONTAL -> transform.setScale(-1f, 1f)
            ExifInterface.ORIENTATION_ROTATE_180 -> transform.setRotate(180f)
            ExifInterface.ORIENTATION_FLIP_VERTICAL -> transform.setScale(1f, -1f)
            ExifInterface.ORIENTATION_TRANSPOSE -> { transform.setRotate(90f); transform.postScale(-1f, 1f) }
            ExifInterface.ORIENTATION_ROTATE_90 -> transform.setRotate(90f)
            ExifInterface.ORIENTATION_TRANSVERSE -> { transform.setRotate(-90f); transform.postScale(-1f, 1f) }
            ExifInterface.ORIENTATION_ROTATE_270 -> transform.setRotate(-90f)
        }
        val edge = max(image.width, image.height)
        if (maxEdge in 1 until edge) transform.postScale(maxEdge.toFloat() / edge, maxEdge.toFloat() / edge)
        if (transform.isIdentity) return image
        val result = Bitmap.createBitmap(image, 0, 0, image.width, image.height, transform, true)
        if (result != image) image.recycle()
        return result
    }

    fun jpeg(image: Bitmap, maxEdge: Int): ByteArray {
        val edge = max(image.width, image.height)
        val scale = if (maxEdge in 1 until edge) maxEdge.toFloat() / edge else 1f
        val scaled = if (scale == 1f) image else Bitmap.createScaledBitmap(image,
            max(1, (image.width * scale).toInt()), max(1, (image.height * scale).toInt()), true)
        val out = ByteArrayOutputStream()
        scaled.compress(Bitmap.CompressFormat.JPEG, 90, out)
        if (scaled !== image) scaled.recycle()
        return out.toByteArray()
    }
}
