package ru.pixdev.labid

import android.app.Activity
import androidx.core.view.isVisible
import android.content.res.ColorStateList
import android.graphics.*
import android.graphics.drawable.*
import android.text.InputFilter
import android.text.InputType
import android.view.*
import android.view.inputmethod.EditorInfo
import android.widget.*

internal const val MATCH = ViewGroup.LayoutParams.MATCH_PARENT
internal const val WRAP = ViewGroup.LayoutParams.WRAP_CONTENT
internal val mint = Color.rgb(139, 228, 192)
internal val subtle = Color.rgb(190, 197, 194)
private val tile = Color.rgb(23, 26, 25)

/** Standard Android text scaling, ripple feedback and accessible touch targets. */
internal class Screens(private val host: Activity) {
    val root = FrameLayout(host)
    private val stack = column()
    private val content = FrameLayout(host)
    private val overlay = View(host).apply { setBackgroundColor(Color.BLACK) }
    private var toolbar: View? = null
    var concealed: Boolean
        get() = overlay.isVisible
        set(value) { overlay.isVisible = value }

    init {
        root.setBackgroundColor(Color.BLACK)
        root.addView(stack, MATCH, MATCH)
        stack.addView(content, LinearLayout.LayoutParams(MATCH, 0, 1f))
        root.addView(overlay, MATCH, MATCH)
        root.setOnApplyWindowInsetsListener { view, windowInsets ->
            val inset = windowInsets.getInsets(WindowInsets.Type.systemBars() or
                WindowInsets.Type.displayCutout() or WindowInsets.Type.ime())
            view.setPadding(inset.left, inset.top, inset.right, inset.bottom)
            windowInsets
        }
    }

    fun dp(value: Int) = (value * host.resources.displayMetrics.density + 0.5f).toInt()
    fun column() = LinearLayout(host).apply { orientation = LinearLayout.VERTICAL }
    fun line() = LinearLayout(host).apply { gravity = Gravity.CENTER_VERTICAL }
    fun text(value: String, size: Int = 16, color: Int = Color.WHITE, medium: Boolean = false) =
        TextView(host).apply {
            text = value
            textSize = size.toFloat()
            setTextColor(color)
            if (medium) typeface = Typeface.create("sans-serif-medium", Typeface.NORMAL)
        }

    fun LinearLayout.space(height: Int) = addView(Space(host), MATCH, dp(height))
    private fun shape(color: Int, radius: Int) = GradientDrawable().apply {
        setColor(color)
        cornerRadius = dp(radius).toFloat()
    }
    private fun ripple(shape: Drawable) = RippleDrawable(ColorStateList.valueOf(0x33FFFFFF), shape, null)

    fun show(view: View) {
        content.removeAllViews()
        content.addView(view, MATCH, MATCH)
    }

    private val pageWidth get() = if (host.resources.configuration.screenWidthDp > 520) dp(520) else MATCH
    private val pageInset get() = dp(16)

    fun body(centerVertically: Boolean = false): LinearLayout {
        val scroll = ScrollView(host).apply { isFillViewport = true }
        val outer = column().apply {
            gravity = if (centerVertically) Gravity.CENTER else Gravity.CENTER_HORIZONTAL
        }
        scroll.addView(outer)
        show(scroll)
        return column().apply {
            setPadding(pageInset, dp(22), pageInset, dp(22))
            outer.addView(this, pageWidth, WRAP)
        }
    }

    fun icon(res: Int, color: Int = subtle) = ImageView(host).apply {
        setImageResource(res)
        setColorFilter(color)
        importantForAccessibility = View.IMPORTANT_FOR_ACCESSIBILITY_NO
    }

    fun button(title: String, primary: Boolean = true, action: () -> Unit) = Button(host).apply {
        isAllCaps = false
        text = title
        textSize = 16f
        setTextColor(if (primary) Color.rgb(6, 36, 27) else mint)
        minHeight = dp(52)
        setPadding(dp(16), dp(12), dp(16), dp(12))
        background = ripple(shape(if (primary) mint else tile, 32))
        stateListAnimator = null
        setOnClickListener { action() }
    }

    fun input(label: String, kind: Int, limit: Int, action: () -> Unit) = EditText(host).apply {
        isSaveEnabled = false
        importantForAutofill = View.IMPORTANT_FOR_AUTOFILL_NO
        if (kind == InputType.TYPE_CLASS_PHONE) {
            // Keep the phone keypad but let the formatter handle pasted punctuation.
            setRawInputType(kind)
            setSelectAllOnFocus(false)
        } else inputType = kind
        hint = label
        textSize = 18f
        setTextColor(Color.WHITE)
        setHintTextColor(subtle)
        minHeight = dp(56)
        setPadding(dp(16), dp(10), dp(16), dp(10))
        background = shape(Color.BLACK, 6).apply { setStroke(dp(1), subtle) }
        filters = arrayOf(InputFilter.LengthFilter(limit))
        imeOptions = EditorInfo.IME_ACTION_DONE or EditorInfo.IME_FLAG_NO_PERSONALIZED_LEARNING
        setSingleLine()
        setOnEditorActionListener { _, id, _ ->
            if (id == EditorInfo.IME_ACTION_DONE) { action(); true } else false
        }
    }

    fun phoneRow(field: EditText, savedNumber: String) = line().apply {
        layoutDirection = View.LAYOUT_DIRECTION_LTR
        isBaselineAligned = false
        val frame = field.background
        field.background = null
        background = frame
        field.setPadding(0, dp(10), dp(16), dp(10))
        field.textDirection = View.TEXT_DIRECTION_LTR
        field.gravity = Gravity.START or Gravity.CENTER_VERTICAL
        val country = text("+7", 18).apply {
            textDirection = View.TEXT_DIRECTION_LTR
            setPadding(dp(16), 0, dp(12), 0)
        }
        addView(country)
        addView(View(host).apply { setBackgroundColor(subtle); alpha = 0.4f }, dp(1), dp(22))
        val bracket = text("(", 18, subtle).apply {
            typeface = field.typeface
            textDirection = View.TEXT_DIRECTION_LTR
            importantForAccessibility = View.IMPORTANT_FOR_ACCESSIBILITY_NO
        }
        addView(bracket, LinearLayout.LayoutParams(WRAP, WRAP).apply { marginStart = dp(12) })
        addView(field, LinearLayout.LayoutParams(0, WRAP, 1f))
        // The empty hint starts at the first digit. Once filled, the opening
        // bracket is part of the local number so copying all text still works.
        field.watchPhone { empty ->
            bracket.text = if (empty) "(" else ""
        }
        if (savedNumber.isNotEmpty()) field.setText(savedNumber)
        importantForAccessibility = View.IMPORTANT_FOR_ACCESSIBILITY_NO
        setOnClickListener {
            if (field.requestFocus()) {
                field.post { field.windowInsetsController?.show(WindowInsets.Type.ime()) }
            }
        }
    }

    fun LinearLayout.header(title: String) {
        addView(text(title, 32).apply { isAccessibilityHeading = true })
        space(20)
    }

    fun LinearLayout.section(title: String) {
        space(20)
        addView(text(title, 15, mint, true).apply { isAccessibilityHeading = true })
        space(10)
    }

    fun LinearLayout.row(res: Int, title: String, value: String = "", top: Boolean = true,
                         bottom: Boolean = true, danger: Boolean = false, tapped: () -> Unit) {
        val color = if (danger) Color.rgb(255, 115, 108) else Color.WHITE
        val start = dp(if (top) 22 else 4).toFloat()
        val end = dp(if (bottom) 22 else 4).toFloat()
        if (!top) space(2)
        addView(line().apply {
            minimumHeight = dp(56)
            setPadding(dp(16), dp(10), dp(16), dp(10))
            background = ripple(shape(tile, 0).apply {
                cornerRadii = floatArrayOf(start, start, start, start, end, end, end, end)
            })
            addView(icon(res, if (danger) color else subtle), dp(22), dp(22))
            addView(text(title, 16, color).apply { setPadding(dp(14), 0, dp(6), 0) },
                LinearLayout.LayoutParams(0, WRAP, 1f))
            if (value.isNotEmpty()) addView(text(value, 15, subtle).apply { maxWidth = dp(124) })
            isFocusable = true
            setOnClickListener { tapped() }
        }, MATCH, WRAP)
    }

    fun brandMark() = icon(R.drawable.logo).apply {
        clearColorFilter()
        scaleType = ImageView.ScaleType.FIT_START
    }

    fun nav(settings: Boolean = false, select: ((Boolean) -> Unit)? = null) {
        toolbar?.let(stack::removeView)
        toolbar = null
        if (select == null) return
        val bar = line().apply {
            setPadding(pageInset, dp(8), dp(10), 0)
            addView(brandMark(), dp(23), dp(26))
            addView(text("  Lab ID", 22, medium = true), LinearLayout.LayoutParams(0, WRAP, 1f))
            addView(icon(if (settings) R.drawable.ic_next else R.drawable.ic_settings, Color.WHITE).apply {
                contentDescription = if (settings) "Вернуться к ID" else "Настройки"
                importantForAccessibility = View.IMPORTANT_FOR_ACCESSIBILITY_YES
                if (settings) rotation = 180f
                setPadding(dp(12), dp(12), dp(12), dp(12))
                background = ripple(shape(Color.BLACK, 24))
                isFocusable = true
                setOnClickListener { select(!settings) }
            }, dp(48), dp(48))
        }
        stack.addView(bar, 0, LinearLayout.LayoutParams(pageWidth, WRAP).apply {
            gravity = Gravity.CENTER_HORIZONTAL
        })
        toolbar = bar
    }

    fun LinearLayout.code(): ImageView {
        val box = object : FrameLayout(host) {
            override fun onMeasure(widthMeasureSpec: Int, heightMeasureSpec: Int) {
                val side = minOf(MeasureSpec.getSize(widthMeasureSpec), dp(352))
                val spec = MeasureSpec.makeMeasureSpec(side, MeasureSpec.EXACTLY)
                super.onMeasure(spec, spec)
            }
        }
        box.background = shape(Color.WHITE, 14)
        box.setPadding(dp(8), dp(8), dp(8), dp(8))
        addView(box, LinearLayout.LayoutParams(MATCH, WRAP).apply { gravity = Gravity.CENTER_HORIZONTAL })
        return ImageView(host).apply {
            contentDescription = "QR-код"
            box.addView(this, MATCH, MATCH)
        }
    }

    fun progress(label: String) {
        show(column().apply {
            gravity = Gravity.CENTER
            addView(ProgressBar(host))
            space(16)
            addView(text(label, 16, subtle))
        })
    }
}
