package com.parkjeongseop.hwp.fonts

import android.net.Uri
import android.os.Bundle
import android.provider.OpenableColumns
import android.text.format.Formatter
import android.view.Menu
import android.view.MenuItem
import android.view.View
import android.view.ViewGroup
import android.widget.BaseAdapter
import android.widget.ListView
import android.widget.TextView
import androidx.activity.result.contract.ActivityResultContracts
import androidx.appcompat.app.AlertDialog
import androidx.appcompat.app.AppCompatActivity
import androidx.appcompat.widget.Toolbar
import androidx.core.view.ViewCompat
import androidx.core.view.WindowInsetsCompat
import androidx.lifecycle.lifecycleScope
import com.parkjeongseop.hwp.R
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import java.io.File

/** 글꼴 관리. 사용자가 가진 글꼴 파일을 앱에 넣어, 문서가 그 글꼴을 쓸 때 제 모양으로 보이게 한다. */
class FontsActivity : AppCompatActivity() {
    private lateinit var store: UserFontStore
    private lateinit var empty: View
    private val adapter = FontAdapter()

    private val pickFonts = registerForActivityResult(ActivityResultContracts.OpenMultipleDocuments()) { uris ->
        if (uris.isNotEmpty()) importFonts(uris)
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setContentView(R.layout.activity_fonts)
        store = UserFontStore(directory(this))
        val toolbar = findViewById<Toolbar>(R.id.toolbar)
        setSupportActionBar(toolbar)
        supportActionBar?.setDisplayHomeAsUpEnabled(true)
        toolbar.setNavigationOnClickListener { finish() }
        ViewCompat.setOnApplyWindowInsetsListener(findViewById(R.id.root)) { view, insets ->
            val bars = insets.getInsets(WindowInsetsCompat.Type.systemBars() or WindowInsetsCompat.Type.displayCutout())
            view.setPadding(bars.left, bars.top, bars.right, bars.bottom)
            WindowInsetsCompat.CONSUMED
        }

        empty = findViewById(R.id.fonts_empty)
        val list = findViewById<ListView>(R.id.fonts_list)
        list.addFooterView(layoutInflater.inflate(R.layout.footer_fonts, list, false), null, false)
        list.adapter = adapter
        list.setOnItemClickListener { _, _, position, _ -> adapter.items.getOrNull(position)?.let(::confirmRemove) }
        refresh()
    }

    override fun onCreateOptionsMenu(menu: Menu): Boolean {
        menu.add(Menu.NONE, MENU_ADD, Menu.NONE, R.string.fonts_add).setShowAsAction(MenuItem.SHOW_AS_ACTION_ALWAYS)
        return true
    }

    override fun onOptionsItemSelected(item: MenuItem): Boolean = when (item.itemId) {
        MENU_ADD -> {
            // 글꼴의 MIME 은 기기마다 달라(font/ttf, application/x-font-ttf, octet-stream) 모든 파일에서 고르게 하고,
            // 받은 뒤 서명으로 글꼴인지 확인한다.
            pickFonts.launch(arrayOf("*/*"))
            true
        }
        else -> super.onOptionsItemSelected(item)
    }

    private fun refresh() {
        adapter.items = store.list()
        adapter.notifyDataSetChanged()
        empty.visibility = if (adapter.items.isEmpty()) View.VISIBLE else View.GONE
    }

    private fun importFonts(uris: List<Uri>) {
        lifecycleScope.launch {
            val failures = withContext(Dispatchers.IO) {
                uris.mapNotNull { uri ->
                    val name = displayName(uri)
                    try {
                        val input = contentResolver.openInputStream(uri) ?: throw java.io.IOException("no stream")
                        input.use { store.add(name, it) }
                        null
                    } catch (_: UserFontStore.NotAFontException) {
                        getString(R.string.fonts_error_not_font, name)
                    } catch (_: UserFontStore.TooLargeException) {
                        getString(R.string.fonts_error_too_large, name)
                    } catch (_: Exception) {
                        getString(R.string.fonts_error_unreadable, name)
                    }
                }
            }
            refresh()
            if (failures.isNotEmpty()) {
                AlertDialog.Builder(this@FontsActivity)
                    .setTitle(R.string.fonts_error_title)
                    .setMessage(failures.joinToString("\n"))
                    .setPositiveButton(R.string.ok, null)
                    .show()
            }
        }
    }

    private fun confirmRemove(font: UserFont) {
        AlertDialog.Builder(this)
            .setMessage(getString(R.string.fonts_remove_message, font.id))
            .setNegativeButton(R.string.cancel, null)
            .setPositiveButton(R.string.fonts_remove) { _, _ ->
                store.remove(font.id)
                refresh()
            }
            .show()
    }

    private fun displayName(uri: Uri): String {
        val fromProvider = runCatching {
            contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use { cursor ->
                if (cursor.moveToFirst()) cursor.getString(0) else null
            }
        }.getOrNull()
        return fromProvider ?: uri.lastPathSegment ?: "font.ttf"
    }

    private inner class FontAdapter : BaseAdapter() {
        var items: List<UserFont> = emptyList()

        override fun getCount(): Int = items.size
        override fun getItem(position: Int): UserFont = items[position]
        override fun getItemId(position: Int): Long = position.toLong()

        override fun getView(position: Int, convertView: View?, parent: ViewGroup): View {
            val view = convertView ?: layoutInflater.inflate(R.layout.item_font, parent, false)
            val font = items[position]
            view.findViewById<TextView>(R.id.title).text = font.id
            view.findViewById<TextView>(R.id.subtitle).text = Formatter.formatShortFileSize(this@FontsActivity, font.size)
            return view
        }
    }

    companion object {
        private const val MENU_ADD = 1

        fun directory(context: android.content.Context): File = File(context.filesDir, "fonts")
    }
}
