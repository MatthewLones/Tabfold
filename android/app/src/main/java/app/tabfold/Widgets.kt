package app.tabfold

import android.app.*
import android.content.Intent
import android.graphics.*
import android.graphics.drawable.*
import android.os.Build
import android.text.InputType
import android.view.*
import android.widget.*
import kotlin.math.roundToInt

const val MATCH = -1
const val WRAP = -2
const val WHITE = Color.WHITE
val BLUE = 0xff0fa6ff.toInt()
val MUTED = 0xff95959a.toInt()
val MINT = 0xff1ccc96.toInt()
val RED = 0xfffa3d2e.toInt()
val CARD = 0xff1d1d1f.toInt()
val FIELD = 0xff2c2c2e.toInt()
val PRIMARY = 0xff008aff.toInt()

fun LinearLayout.put(v: View, w: Int = MATCH, h: Int = WRAP, weight: Float = 0f, top: Int = 0, left: Int = 0) {
    fun px(n: Int) = if (n <= 0) n else (n * resources.displayMetrics.density).roundToInt()
    addView(v, LinearLayout.LayoutParams(px(w), px(h), weight).apply {
        topMargin = px(top)
        leftMargin = px(left)
    })
}

fun View.tap(action: () -> Unit) {
    setOnClickListener {
        performHapticFeedback(HapticFeedbackConstants.CLOCK_TICK)
        action()
    }
    val slop = ViewConfiguration.get(context).scaledTouchSlop
    var x = 0f
    var y = 0f
    var moved = false
    setOnTouchListener { v, e ->
        if (e.actionMasked == MotionEvent.ACTION_DOWN) {
            x = e.x
            y = e.y
            moved = false
            v.animate().scaleX(.97f).scaleY(.97f).setDuration(80).start()
        }
        if (kotlin.math.abs(x-e.x) > slop || kotlin.math.abs(y-e.y) > slop) moved = true
        if (moved || e.actionMasked != MotionEvent.ACTION_MOVE) {
            if (e.actionMasked != MotionEvent.ACTION_DOWN)
                v.animate().scaleX(1f).scaleY(1f).setDuration(130).start()
        }
        if (moved && e.actionMasked == MotionEvent.ACTION_UP) {
            val cancel = MotionEvent.obtain(e)
            cancel.action = MotionEvent.ACTION_CANCEL
            v.onTouchEvent(cancel)
            cancel.recycle()
            true
        } else false
    }
}

open class Widgets : Activity() {
    fun dp(n: Int) = (n * resources.displayMetrics.density).roundToInt()
    val brand by lazy { Typeface.createFromAsset(assets, "Montserrat-Bold.ttf") }
    fun col() = LinearLayout(this).apply { orientation = LinearLayout.VERTICAL }
    fun row() = LinearLayout(this).apply { gravity = Gravity.CENTER_VERTICAL }
    fun shape(color: Int, radius: Int = 25) = GradientDrawable().apply {
        setColor(color)
        cornerRadius = dp(radius).toFloat()
    }
    fun label(s: String, size: Int = 17, weight: Int = 400, color: Int = WHITE, center: Boolean = false) =
        TextView(this).apply {
            text = s
            textSize = size.toFloat()
            typeface = Typeface.create(Typeface.DEFAULT, weight, false)
            includeFontPadding = false
            setTextColor(color)
            gravity = if (center) Gravity.CENTER else Gravity.START or Gravity.CENTER_VERTICAL
        }
    fun button(s: String, primary: Boolean = false, action: () -> Unit) =
        label(s, 16, 600, if (primary) WHITE else BLUE, true).apply {
            background = shape(if (primary) PRIMARY else CARD, 32)
            minHeight = dp(52)
            setPadding(dp(12),dp(8),dp(12),dp(8))
            tap(action)
        }
    fun input(hint: String, value: String = "") = EditText(this).apply {
        this.hint = hint
        setSingleLine(true)
        inputType = InputType.TYPE_CLASS_TEXT or InputType.TYPE_TEXT_FLAG_CAP_SENTENCES
        setText(value)
        setTextColor(WHITE)
        setHintTextColor(0xff88888d.toInt())
        background = shape(FIELD,32)
        textSize = 17f
        setPadding(dp(18),dp(8),dp(14),dp(8))
        minHeight = dp(54)
    }
    fun segments(items: List<String>, index: Int, action: (Int) -> Unit) = row().apply {
        background = shape(0xff303034.toInt())
        setPadding(dp(2),dp(2),dp(2),dp(2))
        items.forEachIndexed { i, s ->
            put(label(s,13,if(i == index) 600 else 400,WHITE,true).apply {
                if (i == index) background = shape(0xff616165.toInt())
                else tap { action(i) }
            },0,30,1f)
        }
    }

    private val shields = mutableMapOf<Window, View>()
    private val logo by lazy { assets.open("Mark.png").use { BitmapFactory.decodeStream(it) } }
    private val palm by lazy { assets.open("Palm.png").use { BitmapFactory.decodeStream(it) } }
    fun gardenMark() = ImageView(this).apply {
        setImageBitmap(logo)
    }
    fun palmIcon(tint: Int) = ImageView(this).apply {
        setImageBitmap(palm)
        setColorFilter(tint)
    }

    private var paused = true
    fun protect(w: Window) {
        w.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
        val shield = FrameLayout(this).apply {
            setBackgroundColor(0xff0082ff.toInt())
            contentDescription = "edensplit"
            isClickable = true
            addView(gardenMark(), FrameLayout.LayoutParams(dp(120), dp(120), Gravity.CENTER))
            visibility = if (paused) View.VISIBLE else View.GONE
        }
        (w.decorView as ViewGroup).addView(shield, ViewGroup.LayoutParams(MATCH,MATCH))
        shields[w] = shield
    }
    override fun onPause() {
        paused = true
        shields.values.forEach { it.visibility = View.VISIBLE }
        super.onPause()
    }
    override fun onResume() {
        super.onResume()
        paused = false
        shields.values.forEach { it.visibility = View.GONE }
    }
    fun secure(d: Dialog) {
        d.window!!.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
        d.show()
        protect(d.window!!)
        d.setOnDismissListener { shields.remove(d.window) }
    }
    fun insets(v: View) {
        if (Build.VERSION.SDK_INT >= 30) {
            v.setOnApplyWindowInsetsListener { view, win ->
                val i = win.getInsets(WindowInsets.Type.systemBars() or WindowInsets.Type.ime() or WindowInsets.Type.displayCutout())
                view.setPadding(i.left,i.top,i.right,i.bottom)
                WindowInsets.CONSUMED
            }
        }
    }
    fun footer(body: LinearLayout, v: View) {
        val panel = body.parent.parent as LinearLayout
        panel.put(v, top = 8)
        panel.setPadding(dp(20),dp(20),dp(20),dp(14))
    }
    fun sheet(title: String, build: (LinearLayout,Dialog) -> Unit): Dialog {
        val dialog = Dialog(this,android.R.style.Theme_Material_NoActionBar)
        val w = dialog.window!!
        w.setBackgroundDrawable(ColorDrawable(0x99000000.toInt()))
        if (Build.VERSION.SDK_INT >= 30) w.setDecorFitsSystemWindows(false)
        w.setSoftInputMode(WindowManager.LayoutParams.SOFT_INPUT_ADJUST_RESIZE)
        val root = FrameLayout(this)
        insets(root)
        val panel = col().apply {
            val r = dp(40).toFloat()
            background = shape(CARD).apply { cornerRadii = floatArrayOf(r,r,r,r,0f,0f,0f,0f) }
            setPadding(dp(20),dp(20),dp(20),0)
        }
        panel.put(row().apply {
            put(label("×",32,300,WHITE,true).apply {
                contentDescription = "Close"
                background = shape(0xff262628.toInt()).apply { setStroke(dp(1),0xff444448.toInt()) }
                tap { dialog.cancel() }
            },44,44)
            put(label(title,17,600,WHITE,true).apply { id = android.R.id.title },0,WRAP,1f)
            put(View(context),44,44)
        })
        val body = col().apply { setPadding(0,dp(26),0,dp(32)) }
        panel.put(ScrollView(this).apply { addView(body) },MATCH,0,1f)
        root.addView(panel,FrameLayout.LayoutParams(MATCH,MATCH).apply { topMargin = dp(6) })
        dialog.setContentView(root)
        build(body,dialog)
        secure(dialog)
        panel.translationY = dp(50).toFloat()
        panel.animate().translationY(0f).setDuration(190).start()
        return dialog
    }
    fun choose(title: String, items: List<String>, action: (Int) -> Unit) {
        secure(AlertDialog.Builder(this).setTitle(title).setItems(items.toTypedArray()) { _, i -> action(i) }
            .setNegativeButton("Cancel",null).create())
    }
    fun confirm(title: String, message: String, action: () -> Unit) {
        secure(AlertDialog.Builder(this).setTitle(title).setMessage(message)
            .setNegativeButton("Cancel",null).setPositiveButton("Confirm") { _, _ -> action() }.create())
    }
    fun toast(s: String) = Toast.makeText(this,s,Toast.LENGTH_LONG).show()
    fun shareText(s: String) {
        startActivity(Intent.createChooser(Intent(Intent.ACTION_SEND).apply {
            type = "text/plain"
            putExtra(Intent.EXTRA_TEXT,s)
        },"Share"))
    }
}
