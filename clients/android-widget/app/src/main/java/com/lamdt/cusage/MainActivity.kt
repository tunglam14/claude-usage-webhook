package com.lamdt.cusage

import android.app.Activity
import android.graphics.drawable.GradientDrawable
import android.os.Bundle
import android.text.Editable
import android.text.TextWatcher
import android.view.View
import android.widget.Button
import android.widget.EditText
import android.widget.LinearLayout
import android.widget.TextView
import java.util.concurrent.Executors

/** Settings screen + live preview of the widget rows. */
class MainActivity : Activity() {

    private val io = Executors.newSingleThreadExecutor()
    private lateinit var settings: Settings
    private lateinit var url: EditText
    private lateinit var color: EditText
    private lateinit var stale: EditText
    private lateinit var preview: LinearLayout
    private lateinit var status: TextView

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setContentView(R.layout.activity_main)
        settings = Settings(this)

        url = findViewById(R.id.url)
        color = findViewById(R.id.color)
        stale = findViewById(R.id.stale)
        preview = findViewById(R.id.preview)
        status = findViewById(R.id.status)

        url.setText(settings.url)
        color.setText(settings.textColorHex)
        stale.setText(settings.staleMinutes.toString())

        buildSwatches(findViewById(R.id.swatches))
        color.addTextChangedListener(object : TextWatcher {
            override fun afterTextChanged(s: Editable?) = renderPreview()
            override fun beforeTextChanged(s: CharSequence?, a: Int, b: Int, c: Int) {}
            override fun onTextChanged(s: CharSequence?, a: Int, b: Int, c: Int) {}
        })

        findViewById<Button>(R.id.save).setOnClickListener { if (save()) refresh() }
        findViewById<Button>(R.id.refresh).setOnClickListener { refresh() }
        findViewById<Button>(R.id.reset_url).setOnClickListener { url.setText(BuildConfig.USAGE_URL) }

        renderPreview()
        refresh()
    }

    private fun save(): Boolean {
        val u = url.text.toString().trim()
        if (!Settings.isValidUrl(u)) {
            url.error = "URL phải bắt đầu bằng http:// hoặc https://"
            return false
        }
        val c = color.text.toString().trim()
        if (c.isNotEmpty() && Settings.parseColor(c) == null) {
            color.error = "Mã màu không hợp lệ (vd #FFFFFF)"
            return false
        }
        val m = stale.text.toString().toIntOrNull()
        if (m == null || m <= 0) {
            stale.error = "Nhập số phút > 0"
            return false
        }
        settings.url = u
        settings.textColorHex = c
        settings.staleMinutes = m
        WidgetRenderer.renderAll(this)
        status.text = "Đã lưu."
        return true
    }

    private fun refresh() {
        status.text = "Đang tải…"
        io.execute {
            val err = runCatching { UsageRepository(this).refresh() }.exceptionOrNull()
            WidgetRenderer.renderAll(this)
            runOnUiThread {
                status.text = err?.let { "(!) Lỗi: ${it.message ?: it.javaClass.simpleName}" } ?: "Đã cập nhật."
                renderPreview()
            }
        }
    }

    private fun renderPreview() {
        preview.removeAllViews()
        val cache = UsageRepository(this).cached()
        val baseColor = Settings.parseColor(color.text.toString()) ?: getColor(R.color.text_primary)
        val accounts = cache?.accounts.orEmpty()
        if (cache == null || accounts.isEmpty()) {
            preview.addView(line("Chưa có dữ liệu", baseColor))
            return
        }
        accounts.forEach { preview.addView(row(RowFormatter.build(this, it, cache, settings), baseColor)) }
    }

    private fun line(text: CharSequence, c: Int) = TextView(this).apply {
        this.text = text
        setTextColor(c)
    }

    /** Same layout as the widget row, bound to normal views for the preview. */
    private fun row(m: RowModel, c: Int): View =
        layoutInflater.inflate(R.layout.widget_row, preview, false).apply {
            RowFormatter.baseColorIds.forEach { findViewById<TextView>(it).setTextColor(c) }
            fun set(id: Int, t: String, color: Int? = null) = findViewById<TextView>(id).apply {
                text = t
                color?.let { setTextColor(it) }
            }
            set(R.id.name, m.name)
            set(R.id.pct5, m.pct5, m.pct5Color ?: c)
            set(R.id.reset5, m.reset5)
            set(R.id.pct7, m.pct7, m.pct7Color ?: c)
            set(R.id.reset7, m.reset7)
            findViewById<View>(R.id.warn).visibility = if (m.outdated) View.VISIBLE else View.INVISIBLE
        }

    private fun buildSwatches(container: LinearLayout) {
        val size = (32 * resources.displayMetrics.density).toInt()
        val margin = (8 * resources.displayMetrics.density).toInt()
        PRESETS.forEach { hex ->
            val v = View(this)
            v.background = GradientDrawable().apply {
                shape = GradientDrawable.OVAL
                setColor(Settings.parseColor(hex) ?: getColor(R.color.text_primary))
                setStroke(2, getColor(R.color.text_secondary))
            }
            v.contentDescription = hex.ifEmpty { "Theo giao diện" }
            v.setOnClickListener { color.setText(hex) }
            container.addView(v, LinearLayout.LayoutParams(size, size).apply { marginEnd = margin })
        }
    }

    override fun onDestroy() {
        io.shutdown()
        super.onDestroy()
    }

    private companion object {
        /** "" = follow light/dark theme. */
        val PRESETS = listOf("", "#FFFFFF", "#000000", "#F5F4EF", "#D97757", "#90CAF9", "#A5D6A7")
    }
}
