package com.parkjeongseop.hwp.home

import android.content.Intent
import android.net.Uri
import android.os.Bundle
import android.text.format.DateUtils
import android.view.LayoutInflater
import android.view.Menu
import android.view.MenuItem
import android.view.View
import android.view.ViewGroup
import android.widget.ImageView
import android.widget.TextView
import androidx.activity.result.contract.ActivityResultContracts
import androidx.appcompat.app.AlertDialog
import androidx.appcompat.app.AppCompatActivity
import androidx.appcompat.widget.SearchView
import androidx.appcompat.widget.Toolbar
import androidx.core.view.ViewCompat
import androidx.core.view.WindowInsetsCompat
import androidx.lifecycle.lifecycleScope
import androidx.recyclerview.widget.GridLayoutManager
import androidx.recyclerview.widget.LinearLayoutManager
import androidx.recyclerview.widget.RecyclerView
import com.parkjeongseop.hwp.R
import com.parkjeongseop.hwp.fonts.FontsActivity
import com.parkjeongseop.hwp.documents.DocumentStore
import com.parkjeongseop.hwp.documents.RecentDocument
import com.parkjeongseop.hwp.documents.RecentDocuments
import com.parkjeongseop.hwp.editor.EditorActivity

/** 홈: 최근 문서, 열기, 새 문서. */
class MainActivity : AppCompatActivity() {
    private lateinit var recents: RecentDocuments
    private lateinit var adapter: RecentAdapter
    private lateinit var list: RecyclerView
    private val preferences by lazy { getSharedPreferences("home", MODE_PRIVATE) }
    private var grid = false
    private var sortByName = false
    private var query = ""

    private val openDocument = registerForActivityResult(ActivityResultContracts.OpenDocument()) { uri ->
        if (uri != null) {
            DocumentStore.persistAccess(this, uri)
            openEditor(uri)
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setContentView(R.layout.activity_main)
        setSupportActionBar(findViewById<Toolbar>(R.id.toolbar))
        recents = RecentDocuments(this)
        adapter = RecentAdapter(ThumbnailLoader(this, lifecycleScope), ::openRecent, ::confirmRemove)
        list = findViewById(R.id.recent_list)
        list.adapter = adapter
        grid = preferences.getBoolean(KEY_GRID, false)
        sortByName = preferences.getBoolean(KEY_SORT_BY_NAME, false)
        applyLayout()
        ViewCompat.setOnApplyWindowInsetsListener(findViewById(R.id.root)) { view, insets ->
            val bars = insets.getInsets(WindowInsetsCompat.Type.systemBars() or WindowInsetsCompat.Type.displayCutout())
            view.setPadding(bars.left, bars.top, bars.right, bars.bottom)
            WindowInsetsCompat.CONSUMED
        }
    }

    override fun onResume() {
        super.onResume()
        refresh()
    }

    override fun onCreateOptionsMenu(menu: Menu): Boolean {
        menuInflater.inflate(R.menu.home, menu)
        val search = menu.findItem(R.id.action_search)
        (search.actionView as SearchView).apply {
            queryHint = getString(R.string.search_hint)
            setOnQueryTextListener(object : SearchView.OnQueryTextListener {
                override fun onQueryTextSubmit(text: String): Boolean {
                    clearFocus()
                    return true
                }

                override fun onQueryTextChange(text: String): Boolean {
                    this@MainActivity.query = text
                    refresh()
                    return true
                }
            })
        }
        search.setOnActionExpandListener(object : MenuItem.OnActionExpandListener {
            override fun onMenuItemActionExpand(item: MenuItem): Boolean = true

            override fun onMenuItemActionCollapse(item: MenuItem): Boolean {
                query = ""
                refresh()
                return true
            }
        })
        return true
    }

    override fun onPrepareOptionsMenu(menu: Menu): Boolean {
        menu.findItem(R.id.action_layout)?.setTitle(if (grid) R.string.action_view_as_list else R.string.action_view_as_icons)
        menu.findItem(R.id.action_sort)?.setTitle(if (sortByName) R.string.action_sort_by_recent else R.string.action_sort_by_name)
        return super.onPrepareOptionsMenu(menu)
    }

    override fun onOptionsItemSelected(item: MenuItem): Boolean = when (item.itemId) {
        R.id.action_new -> {
            startActivity(Intent(this, EditorActivity::class.java).putExtra(EditorActivity.EXTRA_NEW_DOCUMENT, true))
            true
        }
        R.id.action_open -> {
            openDocument.launch(OPEN_MIME_TYPES)
            true
        }
        R.id.action_layout -> {
            grid = !grid
            preferences.edit().putBoolean(KEY_GRID, grid).apply()
            applyLayout()
            invalidateOptionsMenu()
            true
        }
        R.id.action_sort -> {
            sortByName = !sortByName
            preferences.edit().putBoolean(KEY_SORT_BY_NAME, sortByName).apply()
            refresh()
            invalidateOptionsMenu()
            true
        }
        R.id.action_fonts -> {
            startActivity(Intent(this, FontsActivity::class.java))
            true
        }
        R.id.action_licenses -> {
            startActivity(Intent(this, LicensesActivity::class.java))
            true
        }
        else -> super.onOptionsItemSelected(item)
    }

    /** 목록형은 한 줄에 하나, 아이콘형은 화면 너비에 맞춰 여러 칸을 둔다. */
    private fun applyLayout() {
        adapter.grid = grid
        list.layoutManager = if (grid) {
            val density = resources.displayMetrics.density
            val columns = (resources.displayMetrics.widthPixels / (GRID_CELL_DP * density)).toInt().coerceAtLeast(2)
            GridLayoutManager(this, columns)
        } else {
            LinearLayoutManager(this)
        }
        val side = if (grid) (10 * resources.displayMetrics.density).toInt() else 0
        list.setPadding(side, 0, side, 0)
    }

    private fun refresh() {
        val all = recents.list()
        val items = RecentListing.apply(all, query, sortByName) { it.name }
        adapter.submit(items)
        findViewById<View>(R.id.empty).visibility = if (all.isEmpty()) View.VISIBLE else View.GONE
        findViewById<View>(R.id.recent_header).visibility = if (all.isEmpty()) View.GONE else View.VISIBLE
        findViewById<View>(R.id.no_results).visibility = if (all.isNotEmpty() && items.isEmpty()) View.VISIBLE else View.GONE
    }

    private fun openRecent(item: RecentDocument) {
        if (!DocumentStore.hasPersistedAccess(this, item.uri)) {
            recents.remove(item.uri)
            refresh()
            AlertDialog.Builder(this)
                .setTitle(R.string.open_failed_title)
                .setMessage(getString(R.string.recent_access_lost, item.name))
                .setPositiveButton(R.string.ok, null)
                .show()
            return
        }
        openEditor(item.uri)
    }

    private fun confirmRemove(item: RecentDocument) {
        AlertDialog.Builder(this)
            .setTitle(item.name)
            .setMessage(R.string.recent_remove_message)
            .setPositiveButton(R.string.action_remove) { _, _ ->
                recents.remove(item.uri)
                refresh()
            }
            .setNegativeButton(R.string.cancel, null)
            .show()
    }

    private fun openEditor(uri: Uri) {
        startActivity(
            Intent(this, EditorActivity::class.java)
                .setAction(Intent.ACTION_VIEW)
                .setData(uri)
                .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION),
        )
    }

    private class RecentAdapter(
        private val thumbnails: ThumbnailLoader,
        private val onOpen: (RecentDocument) -> Unit,
        private val onLongPress: (RecentDocument) -> Unit,
    ) : RecyclerView.Adapter<RecentAdapter.Holder>() {
        private var items: List<RecentDocument> = emptyList()

        /** 아이콘형이면 true. 바꾸면 줄 모양이 달라지므로 레이아웃 관리자를 함께 바꾼다. */
        var grid = false

        fun submit(next: List<RecentDocument>) {
            items = next
            @Suppress("NotifyDataSetChanged")
            notifyDataSetChanged()
        }

        override fun getItemViewType(position: Int): Int = if (grid) R.layout.item_recent_grid else R.layout.item_recent_list

        override fun onCreateViewHolder(parent: ViewGroup, viewType: Int): Holder =
            Holder(LayoutInflater.from(parent.context).inflate(viewType, parent, false))

        override fun getItemCount(): Int = items.size

        override fun onBindViewHolder(holder: Holder, position: Int) {
            val item = items[position]
            holder.title.text = item.name
            holder.subtitle.text = DateUtils.getRelativeTimeSpanString(item.openedAt)
            thumbnails.bind(holder.thumbnail, item)
            holder.itemView.setOnClickListener { onOpen(item) }
            holder.itemView.setOnLongClickListener {
                onLongPress(item)
                true
            }
        }

        class Holder(view: View) : RecyclerView.ViewHolder(view) {
            val thumbnail: ImageView = view.findViewById(R.id.thumbnail)
            val title: TextView = view.findViewById(R.id.title)
            val subtitle: TextView = view.findViewById(R.id.subtitle)
        }
    }

    private companion object {
        const val KEY_GRID = "layout.grid"
        const val KEY_SORT_BY_NAME = "sort.name"
        /** 아이콘형 한 칸의 최소 너비. */
        const val GRID_CELL_DP = 116
        /** 확장자를 모르는 저장소는 HWP 를 octet-stream 으로 보고하므로 함께 허용하고, 열 때 서명을 확인한다. */
        val OPEN_MIME_TYPES = arrayOf(
            "application/x-hwp",
            "application/haansofthwp",
            "application/vnd.hancom.hwp",
            "application/hwp+zip",
            "application/vnd.hancom.hwpx",
            "application/x-hwpx",
            "application/octet-stream",
        )
    }
}
