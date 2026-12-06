package com.parkjeongseop.hwp.editor

import android.annotation.SuppressLint
import android.content.ActivityNotFoundException
import android.content.ClipData
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Bundle
import android.print.PrintAttributes
import android.print.PrintManager
import android.util.Log
import android.view.Menu
import android.view.MenuItem
import android.view.View
import android.webkit.ConsoleMessage
import android.webkit.RenderProcessGoneDetail
import android.webkit.ValueCallback
import android.webkit.WebChromeClient
import android.webkit.WebResourceRequest
import android.webkit.WebResourceResponse
import android.webkit.WebSettings
import android.webkit.WebView
import android.webkit.WebViewClient
import android.widget.ProgressBar
import androidx.activity.addCallback
import androidx.activity.result.PickVisualMediaRequest
import androidx.activity.result.contract.ActivityResultContract
import androidx.activity.result.contract.ActivityResultContracts
import androidx.appcompat.app.AlertDialog
import androidx.appcompat.app.AppCompatActivity
import androidx.appcompat.widget.Toolbar
import androidx.core.content.FileProvider
import androidx.core.content.IntentCompat
import androidx.core.view.ViewCompat
import androidx.core.view.WindowInsetsCompat
import androidx.lifecycle.lifecycleScope
import androidx.webkit.JavaScriptReplyProxy
import androidx.webkit.WebViewAssetLoader
import androidx.webkit.WebViewCompat
import androidx.webkit.WebViewFeature
import com.parkjeongseop.hwp.BuildConfig
import com.parkjeongseop.hwp.R
import com.parkjeongseop.hwp.fonts.FontsActivity
import com.parkjeongseop.hwp.fonts.UserFontStore
import com.parkjeongseop.hwp.bridge.BridgeCodec
import com.parkjeongseop.hwp.bridge.BridgeException
import com.parkjeongseop.hwp.bridge.BridgeProtocol
import com.parkjeongseop.hwp.bridge.InboundMessage
import com.parkjeongseop.hwp.bridge.NativeCommand
import com.parkjeongseop.hwp.bridge.PrintRequest
import com.parkjeongseop.hwp.bridge.SaveRequest
import com.parkjeongseop.hwp.bridge.ShareRequest
import com.parkjeongseop.hwp.documents.DocumentFormat
import com.parkjeongseop.hwp.documents.DocumentStore
import com.parkjeongseop.hwp.documents.OpenedDocument
import com.parkjeongseop.hwp.documents.RecentDocuments
import com.parkjeongseop.hwp.documents.StoredThumbnails
import com.parkjeongseop.hwp.media.ImageNormalizer
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.suspendCancellableCoroutine
import kotlinx.coroutines.withContext
import org.json.JSONObject
import java.io.File
import java.util.Base64
import java.util.UUID
import kotlin.coroutines.resume
import kotlin.math.max

/**
 * 문서 하나를 편집하는 화면. 화면은 upstream rhwp-studio(WebView), 이 클래스는 브리지 상대편이다.
 * 파일 앱·카카오톡의 VIEW/SEND 인텐트와 홈 화면의 열기·새 문서가 모두 이 화면으로 들어온다.
 */
class EditorActivity : AppCompatActivity() {
    private lateinit var webView: WebView
    private lateinit var toolbar: Toolbar
    private lateinit var progress: ProgressBar

    private var document: OpenedDocument? = null
    private var isNewDocument = false
    private var replyProxy: JavaScriptReplyProxy? = null
    private var dirty = false
    private var hasDocument = false
    private var closeAfterSave = false
    private val documentBytes = mutableMapOf<String, ByteArray>()

    private var pendingCreateDocument: CompletableDeferred<Uri?>? = null
    private var pendingImage: CompletableDeferred<Uri?>? = null
    private var cameraUri: Uri? = null
    private var fileChooserCallback: ValueCallback<Array<Uri>>? = null

    private val createDocumentLauncher = registerForActivityResult(CreateDocumentContract()) { uri ->
        pendingCreateDocument?.complete(uri)
        pendingCreateDocument = null
    }

    // 그림 넣기(media.pickImage): 사진 선택기, 카메라, 파일 선택.
    private val pickVisualMedia = registerForActivityResult(ActivityResultContracts.PickVisualMedia()) { uri -> completeImage(uri) }
    private val takePicture = registerForActivityResult(ActivityResultContracts.TakePicture()) { ok -> completeImage(if (ok) cameraUri else null) }
    private val getImageContent = registerForActivityResult(ActivityResultContracts.GetContent()) { uri -> completeImage(uri) }

    /** upstream 의 다른 `<input type=file>`(글꼴 등)은 시스템 파일 선택기로 잇는다. */
    private val fileChooserLauncher = registerForActivityResult(ActivityResultContracts.StartActivityForResult()) { result ->
        fileChooserCallback?.onReceiveValue(WebChromeClient.FileChooserParams.parseResult(result.resultCode, result.data))
        fileChooserCallback = null
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setContentView(R.layout.activity_editor)
        toolbar = findViewById(R.id.toolbar)
        progress = findViewById(R.id.progress)
        webView = findViewById(R.id.web_view)
        setSupportActionBar(toolbar)
        supportActionBar?.setDisplayHomeAsUpEnabled(true)
        applySystemInsets(findViewById(R.id.root))

        if (!configureWebView()) return
        onBackPressedDispatcher.addCallback(this) { attemptClose() }
        lifecycleScope.launch { openFromIntent(intent) }
    }

    override fun onDestroy() {
        if (::webView.isInitialized) {
            webView.stopLoading()
            webView.destroy()
        }
        super.onDestroy()
    }

    override fun onCreateOptionsMenu(menu: Menu): Boolean {
        menuInflater.inflate(R.menu.editor, menu)
        return true
    }

    override fun onPrepareOptionsMenu(menu: Menu): Boolean {
        for (index in 0 until menu.size()) menu.getItem(index).isEnabled = hasDocument
        return super.onPrepareOptionsMenu(menu)
    }

    override fun onOptionsItemSelected(item: MenuItem): Boolean {
        val command = when (item.itemId) {
            android.R.id.home -> { attemptClose(); return true }
            R.id.action_save -> NativeCommand.SAVE
            R.id.action_save_as_hwp -> NativeCommand.SAVE_AS_HWP
            R.id.action_save_as_hwpx -> NativeCommand.SAVE_AS_HWPX
            R.id.action_share -> NativeCommand.SHARE
            R.id.action_export_pdf -> NativeCommand.EXPORT_PDF
            R.id.action_print -> NativeCommand.PRINT
            else -> return super.onOptionsItemSelected(item)
        }
        sendCommand(command)
        return true
    }

    // region 문서 열기

    private suspend fun openFromIntent(intent: Intent) {
        val uri = when (intent.action) {
            Intent.ACTION_SEND -> IntentCompat.getParcelableExtra(intent, Intent.EXTRA_STREAM, Uri::class.java)
            else -> intent.data
        }
        if (uri == null || intent.getBooleanExtra(EXTRA_NEW_DOCUMENT, false)) {
            isNewDocument = true
            showTitle(getString(R.string.new_document))
            loadEditor(null)
            return
        }
        progress.visibility = View.VISIBLE
        try {
            if (intent.flags and Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION != 0) {
                DocumentStore.persistAccess(this, uri)
            }
            val loaded = withContext(Dispatchers.IO) { DocumentStore.load(this@EditorActivity, uri) }
            document = loaded.document
            RecentDocuments(this).record(uri, loaded.document.fileName)
            showTitle(loaded.document.fileName)
            loadEditor(loaded.bytes)
        } catch (error: Exception) {
            progress.visibility = View.GONE
            showAlert(getString(R.string.open_failed_title), error.message ?: error.toString())
            finish()
        }
    }

    private fun loadEditor(bytes: ByteArray?) {
        val builder = Uri.Builder()
            .scheme("https")
            .authority(BridgeProtocol.ASSET_HOST)
            .path("${BridgeProtocol.WEB_PATH}index.html")
            .appendQueryParameter("chrome", "embed")
            // 편집기 언어: 기기 언어가 한국어면 ko, 아니면 en. upstream 은 기기 언어를 스스로 따르지 않는다.
            .appendQueryParameter("lang", if (resources.configuration.locales[0].language == "ko") "ko" else "en")
        val current = document
        if (bytes != null && current != null) {
            val token = UUID.randomUUID().toString()
            documentBytes[token] = bytes
            builder.appendQueryParameter("url", "${BridgeProtocol.ORIGIN}${BridgeProtocol.DOCUMENT_PATH}$token")
            builder.appendQueryParameter("filename", current.fileName)
        }
        webView.loadUrl(builder.build().toString())
    }

    // endregion

    // region WebView 구성

    @SuppressLint("SetJavaScriptEnabled")
    private fun configureWebView(): Boolean {
        if (!WebViewFeature.isFeatureSupported(WebViewFeature.WEB_MESSAGE_LISTENER)) {
            showAlert(getString(R.string.open_failed_title), getString(R.string.error_webview_outdated))
            finish()
            return false
        }
        WebView.setWebContentsDebuggingEnabled(BuildConfig.DEBUG)
        webView.settings.apply {
            javaScriptEnabled = true
            domStorageEnabled = true
            allowFileAccess = false
            allowContentAccess = false
            mixedContentMode = WebSettings.MIXED_CONTENT_NEVER_ALLOW
            builtInZoomControls = false
            displayZoomControls = false
            textZoom = 100
            setSupportMultipleWindows(false)
        }

        val assetLoader = WebViewAssetLoader.Builder()
            .setDomain(BridgeProtocol.ASSET_HOST)
            .addPathHandler(BridgeProtocol.WEB_PATH, WebAssetHandler(assets))
            .addPathHandler(BridgeProtocol.DOCUMENT_PATH, DocumentHandler { token -> documentBytes[token] })
            .addPathHandler(BridgeProtocol.USER_FONTS_PATH, UserFontsHandler(UserFontStore(FontsActivity.directory(this))))
            .build()

        webView.webViewClient = object : WebViewClient() {
            override fun shouldInterceptRequest(view: WebView, request: WebResourceRequest): WebResourceResponse? =
                assetLoader.shouldInterceptRequest(request.url)

            override fun shouldOverrideUrlLoading(view: WebView, request: WebResourceRequest): Boolean {
                if (request.url.host == BridgeProtocol.ASSET_HOST) return false
                openExternally(request.url)
                return true
            }

            override fun onPageFinished(view: WebView, url: String) {
                progress.visibility = View.GONE
            }

            override fun onRenderProcessGone(view: WebView, detail: RenderProcessGoneDetail): Boolean {
                Log.e(TAG, "WebView 렌더러 종료 (crash=${detail.didCrash()})")
                showAlert(getString(R.string.editor_crashed_title), getString(R.string.editor_crashed_message))
                finish()
                return true
            }
        }

        webView.webChromeClient = object : WebChromeClient() {
            override fun onShowFileChooser(
                webView: WebView,
                filePathCallback: ValueCallback<Array<Uri>>,
                fileChooserParams: FileChooserParams,
            ): Boolean {
                fileChooserCallback?.onReceiveValue(null)
                fileChooserCallback = filePathCallback
                return try {
                    fileChooserLauncher.launch(fileChooserParams.createIntent())
                    true
                } catch (_: ActivityNotFoundException) {
                    fileChooserCallback = null
                    false
                }
            }

            override fun onConsoleMessage(message: ConsoleMessage): Boolean {
                if (BuildConfig.DEBUG) Log.d(TAG, "web: ${message.message()} (${message.sourceId()}:${message.lineNumber()})")
                return true
            }
        }

        WebViewCompat.addWebMessageListener(
            webView,
            BridgeProtocol.JS_OBJECT_NAME,
            setOf(BridgeProtocol.ORIGIN),
        ) { _, message, _, isMainFrame, reply ->
            if (!isMainFrame) return@addWebMessageListener
            replyProxy = reply
            message.data?.let(::handleMessage)
        }
        return true
    }

    private fun applySystemInsets(root: View) {
        ViewCompat.setOnApplyWindowInsetsListener(root) { view, insets ->
            val bars = insets.getInsets(WindowInsetsCompat.Type.systemBars() or WindowInsetsCompat.Type.displayCutout())
            val ime = insets.getInsets(WindowInsetsCompat.Type.ime())
            view.setPadding(bars.left, bars.top, bars.right, max(bars.bottom, ime.bottom))
            WindowInsetsCompat.CONSUMED
        }
    }

    // endregion

    // region 브리지

    private fun handleMessage(text: String) {
        val message = BridgeCodec.parse(text) ?: run {
            Log.w(TAG, "알 수 없는 브리지 메시지를 무시합니다.")
            return
        }
        when (message.kind) {
            "notify" -> handleNotify(message)
            "request" -> message.id?.let { id -> lifecycleScope.launch { handleRequest(id, message) } }
        }
    }

    private fun handleNotify(message: InboundMessage) {
        when (message.method) {
            "document.stateChanged" -> {
                dirty = message.params.optBoolean("dirty")
                hasDocument = message.params.optBoolean("hasDocument")
                message.params.optString("fileName").takeIf { it.isNotEmpty() }?.let(::showTitle)
                invalidateOptionsMenu()
            }
            "document.thumbnail" -> {
                // 파일이 있는 문서만 보관한다. 새 문서는 저장한 뒤에 다시 온다.
                val uri = document?.uri ?: return
                if (message.params.optString("mimeType") != "image/jpeg") return
                val data = message.params.optString("data")
                lifecycleScope.launch(Dispatchers.IO) {
                    runCatching { decodeBase64(data) }.getOrNull()
                        ?.let { StoredThumbnails.of(this@EditorActivity).save(uri.toString(), it) }
                }
            }
            "app.log" -> Log.i(TAG, "web[${message.params.optString("level")}] ${message.params.optString("message")}")
        }
    }

    private suspend fun handleRequest(id: Int, message: InboundMessage) {
        try {
            when (message.method) {
                "app.ready" -> {
                    send(BridgeCodec.response(id, JSONObject().put("platform", "android").put("appVersion", BuildConfig.VERSION_NAME)))
                    sendInitialEvent()
                }
                "document.save" -> {
                    val result = save(SaveRequest.from(message.params))
                    send(BridgeCodec.response(id, result))
                    if (closeAfterSave && result.optBoolean("saved")) {
                        closeAfterSave = false
                        finish()
                    }
                }
                "document.share" -> send(BridgeCodec.response(id, share(ShareRequest.from(message.params))))
                "document.print", "document.exportPdf" -> send(BridgeCodec.response(id, print(PrintRequest.from(message.params))))
                "media.pickImage" -> send(BridgeCodec.response(id, pickImage()))
                else -> throw BridgeException.failed(getString(R.string.error_unsupported_request, message.method))
            }
        } catch (error: BridgeException) {
            if (message.method == "document.save") closeAfterSave = false
            send(BridgeCodec.error(id, error.code, error.message ?: ""))
        } catch (error: Exception) {
            if (message.method == "document.save") closeAfterSave = false
            Log.e(TAG, "브리지 요청 실패: ${message.method}", error)
            send(BridgeCodec.error(id, "failed", error.message ?: error.toString()))
        }
    }

    private fun sendInitialEvent() {
        val current = document
        if (isNewDocument || current == null) {
            send(BridgeCodec.event("document.new"))
        } else {
            send(BridgeCodec.event(
                "document.opened",
                JSONObject().put("fileName", current.fileName).put("canSaveInPlace", current.canSaveInPlace),
            ))
        }
    }

    private fun sendCommand(command: NativeCommand) {
        send(BridgeCodec.event("command", JSONObject().put("id", command.id)))
    }

    private fun send(json: String) {
        val proxy = replyProxy
        if (proxy == null) {
            Log.w(TAG, "웹이 아직 준비되지 않아 메시지를 보내지 못했습니다.")
            return
        }
        proxy.postMessage(json)
    }

    // endregion

    // region 저장·공유·인쇄

    private suspend fun save(request: SaveRequest): JSONObject {
        val bytes = decodeBase64(request.data)
        val current = document
        if (request.mode == "save" && current != null && current.canSaveInPlace && current.format.extension == request.format) {
            if (request.contentLoss.count > 0 || request.dropsPassword) {
                val confirmed = confirm(getString(R.string.overwrite_title), overwriteWarning(request), getString(R.string.action_overwrite))
                if (!confirmed) throw BridgeException.cancelled()
            }
            withContext(Dispatchers.IO) { DocumentStore.write(this@EditorActivity, current.uri, bytes) }
            return saveResult(current.fileName, true)
        }

        if (request.dropsPassword && !confirm(getString(R.string.save_without_password_title), getString(R.string.save_without_password_message), getString(R.string.action_continue))) {
            throw BridgeException.cancelled()
        }
        val format = DocumentFormat.fromExtension(request.format) ?: DocumentFormat.HWP
        val deferred = CompletableDeferred<Uri?>()
        pendingCreateDocument = deferred
        createDocumentLauncher.launch(request.fileName to format.mimeType)
        val target = deferred.await() ?: throw BridgeException.cancelled()
        withContext(Dispatchers.IO) { DocumentStore.write(this@EditorActivity, target, bytes) }
        DocumentStore.persistAccess(this, target)
        val savedName = DocumentStore.displayName(this, target) ?: request.fileName
        document = OpenedDocument(target, savedName, format, canSaveInPlace = true)
        isNewDocument = false
        RecentDocuments(this).record(target, savedName)
        if (request.contentLoss.count > 0) {
            showAlert(getString(R.string.content_loss_title), request.contentLoss.notice ?: getString(R.string.content_loss_count, request.contentLoss.count))
        }
        return saveResult(savedName, true)
    }

    private fun share(request: ShareRequest): JSONObject {
        val bytes = decodeBase64(request.data)
        val file = writeOutgoing(request.fileName, bytes)
        val uri = FileProvider.getUriForFile(this, "$packageName.files", file)
        val format = DocumentFormat.fromExtension(request.format) ?: DocumentFormat.HWP
        val send = Intent(Intent.ACTION_SEND).apply {
            type = format.mimeType
            putExtra(Intent.EXTRA_STREAM, uri)
            clipData = ClipData.newRawUri(request.fileName, uri)
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        }
        startActivity(Intent.createChooser(send, getString(R.string.action_share)))
        return JSONObject().put("completed", true)
    }

    /** 인쇄와 PDF 내보내기. Android 인쇄 대화상자에서 프린터 또는 "PDF로 저장"을 고른다. */
    private suspend fun print(request: PrintRequest): JSONObject {
        val jobName = request.name ?: title?.toString() ?: getString(R.string.app_name)
        val finished = CompletableDeferred<Unit>()
        val adapter = FinishAwarePrintAdapter(webView.createPrintDocumentAdapter(jobName)) { finished.complete(Unit) }
        val attributes = PrintAttributes.Builder()
            .setMediaSize(PrintMedia.mediaSize(request.pageWidthMm, request.pageHeightMm))
            .setMinMargins(PrintAttributes.Margins.NO_MARGINS)
            .build()
        val printManager = getSystemService(Context.PRINT_SERVICE) as PrintManager
        val job = printManager.print(jobName, adapter, attributes)
        finished.await()
        return JSONObject().put("completed", !job.isCancelled && !job.isFailed)
    }

    private enum class ImageSource { LIBRARY, CAMERA, FILES }

    private suspend fun pickImage(): JSONObject {
        val source = chooseImageSource() ?: throw BridgeException.cancelled()
        val deferred = CompletableDeferred<Uri?>()
        pendingImage = deferred
        try {
            when (source) {
                ImageSource.LIBRARY -> pickVisualMedia.launch(PickVisualMediaRequest(ActivityResultContracts.PickVisualMedia.ImageOnly))
                ImageSource.CAMERA -> {
                    val folder = File(cacheDir, "camera").apply { mkdirs() }
                    val uri = FileProvider.getUriForFile(this, "$packageName.files", File(folder, "photo-${UUID.randomUUID()}.jpg"))
                    cameraUri = uri
                    takePicture.launch(uri)
                }
                ImageSource.FILES -> getImageContent.launch("image/*")
            }
        } catch (_: ActivityNotFoundException) {
            pendingImage = null
            throw BridgeException.failed(getString(R.string.error_no_photo_app))
        }
        val uri = deferred.await() ?: throw BridgeException.cancelled()
        val picked = withContext(Dispatchers.IO) {
            ImageNormalizer.load(this@EditorActivity, uri, fromCamera = source == ImageSource.CAMERA)
        }
        return JSONObject()
            .put("name", picked.name)
            .put("mimeType", picked.mimeType)
            .put("data", Base64.getEncoder().encodeToString(picked.bytes))
    }

    private suspend fun chooseImageSource(): ImageSource? = suspendCancellableCoroutine { continuation ->
        val sources = buildList {
            add(ImageSource.LIBRARY to getString(R.string.image_source_library))
            if (packageManager.hasSystemFeature(PackageManager.FEATURE_CAMERA_ANY)) add(ImageSource.CAMERA to getString(R.string.image_source_camera))
            add(ImageSource.FILES to getString(R.string.image_source_files))
        }
        val dialog = AlertDialog.Builder(this)
            .setTitle(R.string.image_source_title)
            .setItems(sources.map { it.second }.toTypedArray()) { _, which ->
                if (continuation.isActive) continuation.resume(sources[which].first)
            }
            .setNegativeButton(R.string.cancel) { _, _ -> if (continuation.isActive) continuation.resume(null) }
            .setOnCancelListener { if (continuation.isActive) continuation.resume(null) }
            .show()
        continuation.invokeOnCancellation { dialog.dismiss() }
    }

    private fun completeImage(uri: Uri?) {
        pendingImage?.complete(uri)
        pendingImage = null
    }

    private fun saveResult(fileName: String, canSaveInPlace: Boolean): JSONObject =
        JSONObject().put("saved", true).put("fileName", fileName).put("canSaveInPlace", canSaveInPlace)

    private fun writeOutgoing(fileName: String, bytes: ByteArray): File {
        val folder = File(cacheDir, "outgoing/${UUID.randomUUID()}").apply { mkdirs() }
        val safeName = fileName.replace('/', '_').ifBlank { getString(R.string.default_document_name) }
        return File(folder, safeName).apply { writeBytes(bytes) }
    }

    private fun decodeBase64(value: String): ByteArray = try {
        Base64.getDecoder().decode(value)
    } catch (_: IllegalArgumentException) {
        throw BridgeException.failed(getString(R.string.error_document_corrupt))
    }

    private fun overwriteWarning(request: SaveRequest): String = buildList {
        if (request.dropsPassword) add(getString(R.string.overwrite_drops_password))
        if (request.contentLoss.count > 0) {
            add(getString(R.string.overwrite_content_loss, request.contentLoss.count))
            request.contentLoss.notice?.let(::add)
        }
        add(getString(R.string.overwrite_keep_original))
    }.joinToString("\n\n")

    // endregion

    // region 화면 동작

    private fun attemptClose() {
        if (!dirty) {
            finish()
            return
        }
        AlertDialog.Builder(this)
            .setTitle(R.string.unsaved_title)
            .setPositiveButton(R.string.unsaved_save_and_close) { _, _ ->
                closeAfterSave = true
                sendCommand(NativeCommand.SAVE)
            }
            .setNegativeButton(R.string.unsaved_discard) { _, _ -> finish() }
            .setNeutralButton(R.string.cancel, null)
            .show()
    }

    private fun showTitle(value: String) {
        supportActionBar?.title = value
    }

    private fun openExternally(uri: Uri) {
        try {
            startActivity(Intent(Intent.ACTION_VIEW, uri).addCategory(Intent.CATEGORY_BROWSABLE))
        } catch (_: ActivityNotFoundException) {
            Log.w(TAG, "링크를 열 앱이 없습니다: $uri")
        }
    }

    private fun showAlert(title: String, message: String) {
        AlertDialog.Builder(this).setTitle(title).setMessage(message).setPositiveButton(R.string.ok, null).show()
    }

    private suspend fun confirm(title: String, message: String, positive: String): Boolean =
        suspendCancellableCoroutine { continuation ->
            val dialog = AlertDialog.Builder(this)
                .setTitle(title)
                .setMessage(message)
                .setPositiveButton(positive) { _, _ -> if (continuation.isActive) continuation.resume(true) }
                .setNegativeButton(R.string.cancel) { _, _ -> if (continuation.isActive) continuation.resume(false) }
                .setOnCancelListener { if (continuation.isActive) continuation.resume(false) }
                .show()
            continuation.invokeOnCancellation { dialog.dismiss() }
        }

    // endregion

    /** 저장 위치 선택. 형식마다 MIME 이 달라 입력으로 (파일 이름, MIME) 을 받는다. */
    private class CreateDocumentContract : ActivityResultContract<Pair<String, String>, Uri?>() {
        override fun createIntent(context: Context, input: Pair<String, String>): Intent =
            Intent(Intent.ACTION_CREATE_DOCUMENT)
                .addCategory(Intent.CATEGORY_OPENABLE)
                .setType(input.second)
                .putExtra(Intent.EXTRA_TITLE, input.first)

        override fun parseResult(resultCode: Int, intent: Intent?): Uri? =
            if (resultCode == RESULT_OK) intent?.data else null
    }

    companion object {
        private const val TAG = "YeollinEditor"
        const val EXTRA_NEW_DOCUMENT = "com.parkjeongseop.hwp.NEW_DOCUMENT"
    }
}
