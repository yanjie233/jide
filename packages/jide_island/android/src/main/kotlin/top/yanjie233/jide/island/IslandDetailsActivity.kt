package top.yanjie233.jide.island

import android.app.Activity
import android.content.SharedPreferences
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.view.ViewGroup
import android.widget.Button
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.TextView

/** Private notification destination. Read the latest snapshot rather than shipping tasks in intents. */
class IslandDetailsActivity : Activity() {
    private val preferences by lazy { getSharedPreferences("jide_island", MODE_PRIVATE) }
    private val handler = Handler(Looper.getMainLooper())
    private var resumed = false
    private var rendered = false
    private var renderedSignature: String? = null
    private val refresh = object : Runnable {
        override fun run() {
            if (!resumed) return
            render()
            handler.postDelayed(this, 60_000L)
        }
    }
    private val listener = SharedPreferences.OnSharedPreferenceChangeListener { _, key ->
        if (key == "snapshot" || key == "signature" || key == "status") {
            runOnUiThread { if (resumed) render() }
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        title = getString(R.string.island_details_title)
    }

    override fun onResume() {
        super.onResume()
        resumed = true
        preferences.registerOnSharedPreferenceChangeListener(listener)
        render()
        handler.postDelayed(refresh, 60_000L)
    }

    override fun onPause() {
        resumed = false
        handler.removeCallbacks(refresh)
        preferences.unregisterOnSharedPreferenceChangeListener(listener)
        super.onPause()
    }

    private fun render() {
        val model = IslandEngine.currentPresentation(this)
        if (rendered && renderedSignature == model?.signature) return
        rendered = true
        renderedSignature = model?.signature
        val padding = (20 * resources.displayMetrics.density).toInt()
        val content = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(padding, padding, padding, padding)
        }
        fun label(value: String, size: Float, selectable: Boolean = false) = TextView(this).apply {
            text = value
            textSize = size
            setPadding(0, padding / 3, 0, padding / 3)
            setTextIsSelectable(selectable)
        }
        content.addView(label(model?.let { getString(R.string.island_details_count, it.tasks.size) }
            ?: getString(R.string.island_details_title), 24f))
        if (model == null) {
            content.addView(label(getString(R.string.island_details_empty), 16f))
        } else {
            content.addView(label(model.detail, 14f))
            model.lines.forEach { content.addView(label(it, 18f, selectable = true)) }
        }
        content.addView(Button(this).apply {
            text = getString(R.string.island_open_app)
            setOnClickListener {
                packageManager.getLaunchIntentForPackage(packageName)?.let { startActivity(it) }
            }
        })
        setContentView(ScrollView(this).apply {
            addView(content, ViewGroup.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT))
        })
    }
}
