package top.yanjie233.jide.island

import android.app.Activity
import android.content.SharedPreferences
import android.content.res.Configuration
import android.content.res.ColorStateList
import android.graphics.Color
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.os.Bundle
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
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
        val night = (resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK) == Configuration.UI_MODE_NIGHT_YES
        fun tone(day: String, dark: String) = Color.parseColor(if (night) dark else day)
        fun dp(n: Int) = (n * resources.displayMetrics.density + 0.5f).toInt()
        val backgroundInk = tone("#F3F6FB", "#101623")
        val paper = tone("#FFFFFF", "#1B2435")
        val ink = tone("#16243C", "#F1F5FF")
        val muted = tone("#53647D", "#B1BFD6")
        val accent = tone("#2854D8", "#A9C3FF")
        val content = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(dp(16), dp(18), dp(16), dp(24))
        }
        fun label(value: String, size: Float, color: Int, bold: Boolean = false) = TextView(this).apply {
            text = value
            textSize = size
            setTextColor(color)
            if (bold) setTypeface(typeface, Typeface.BOLD)
            setLineSpacing(dp(2).toFloat(), 1f)
            setPadding(0, dp(3), 0, dp(3))
        }
        fun block(gap: Int) = LinearLayout.LayoutParams(
            ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT
        ).apply { topMargin = dp(gap) }
        content.addView(label(model?.let { getString(R.string.island_details_count, it.tasks.size) }
            ?: getString(R.string.island_details_title), 26f, ink, true))
        if (model == null) {
            content.addView(label(getString(R.string.island_details_empty), 16f, muted))
        } else {
            content.addView(label(model.detail, 14f, muted))
            val time = SimpleDateFormat("MM-dd HH:mm", Locale.CHINA)
            model.tasks.forEach { task ->
                val card = LinearLayout(this).apply {
                    orientation = LinearLayout.VERTICAL
                    setPadding(dp(16), dp(10), dp(16), dp(10))
                    background = GradientDrawable().apply {
                        setColor(paper)
                        cornerRadius = dp(16).toFloat()
                    }
                }
                val dueInk = if (task.due <= System.currentTimeMillis()) tone("#B62D45", "#FF9CAB") else accent
                card.addView(label(time.format(Date(task.due)), 14f, dueInk, true))
                card.addView(label(task.title, 18f, ink).apply { setTextIsSelectable(true) })
                content.addView(card, block(10))
            }
        }
        content.addView(Button(this).apply {
            text = getString(R.string.island_open_app)
            textSize = 16f
            minHeight = dp(48)
            backgroundTintList = ColorStateList.valueOf(accent)
            setTextColor(tone("#FFFFFF", "#082460"))
            setOnClickListener {
                packageManager.getLaunchIntentForPackage(packageName)?.let { startActivity(it) }
            }
        }, block(16))
        setContentView(ScrollView(this).apply {
            setBackgroundColor(backgroundInk)
            fitsSystemWindows = true
            isFillViewport = true
            addView(content, ViewGroup.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT))
        })
    }
}
