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
import androidx.appcompat.widget.Toolbar
import androidx.core.view.ViewCompat
import androidx.core.view.WindowInsetsCompat
import androidx.lifecycle.lifecycleScope
import androidx.recyclerview.widget.LinearLayoutManager
import androidx.recyclerview.widget.RecyclerView
import com.parkjeongseop.hwp.R
import com.parkjeongseop.hwp.documents.DocumentStore
import com.parkjeongseop.hwp.documents.RecentDocument
import com.parkjeongseop.hwp.documents.RecentDocuments
import com.parkjeongseop.hwp.editor.EditorActivity

/** 홈: 최근 문서, 열기, 새 문서. */
class MainActivity : AppCompatActivity() {
    private lateinit var recents: RecentDocuments
    private lateinit var adapter: RecentAdapter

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
        findViewById<RecyclerView>(R.id.recent_list).apply {
            layoutManager = LinearLayoutManager(this@MainActivity)
            adapter = this@MainActivity.adapter
        }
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
        return true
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
        R.id.action_licenses -> {
            startActivity(Intent(this, LicensesActivity::class.java))
            true
        }
        else -> super.onOptionsItemSelected(item)
    }

    private fun refresh() {
        val items = recents.list()
        adapter.submit(items)
        findViewById<View>(R.id.empty).visibility = if (items.isEmpty()) View.VISIBLE else View.GONE
        findViewById<View>(R.id.recent_header).visibility = if (items.isEmpty()) View.GONE else View.VISIBLE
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

        fun submit(next: List<RecentDocument>) {
            items = next
            @Suppress("NotifyDataSetChanged")
            notifyDataSetChanged()
        }

        override fun onCreateViewHolder(parent: ViewGroup, viewType: Int): Holder =
            Holder(LayoutInflater.from(parent.context).inflate(R.layout.item_recent_list, parent, false))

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
