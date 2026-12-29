package app.tabfold

import android.app.Dialog
import android.graphics.BitmapFactory
import android.graphics.drawable.ColorDrawable
import android.os.Build
import android.view.Gravity
import android.view.KeyEvent
import android.view.View
import android.widget.*

// A protected, separate window preserves an in-progress form across a preview replay.
class Welcome(private val app: MainActivity) {
    private val preferences = app.getSharedPreferences("welcome", 0)
    private val replay = app.assets.list("")?.contains("replay-welcome") == true
    private var active: Dialog? = null
    private val illustration by lazy { app.assets.open("Pizza.png").use { BitmapFactory.decodeStream(it) } }

    fun background() {
        if (replay) close()
    }

    fun close() {
        active?.dismiss()
        active = null
    }

    fun show() = with(app) {
        if (active != null || isFinishing || isDestroyed ||
            (!replay && preferences.getBoolean("completedV1",false))) return@with
        val canStart = books.isEmpty() && !hasOpenSheet()
        val tour = Dialog(app,android.R.style.Theme_Material_NoActionBar)
        active = tour
        val w = tour.window!!
        w.setBackgroundDrawable(ColorDrawable(INK))
        if (Build.VERSION.SDK_INT >= 30) w.setDecorFitsSystemWindows(false)
        val root = col()
        insets(root)
        tour.setContentView(root)
        var step = 0
        val friends = mutableSetOf("Alex","Mia")
        fun money(dollars: Int) = "$" + dollars + ".00"
        fun share(total: Int) = total / (friends.size + 1)
        fun finish() {
            if (!replay) preferences.edit().putBoolean("completedV1",true).apply()
            close()
        }
        fun renderStep(animate: Boolean = true) {
            root.removeAllViews()
            val panel = col().apply { setPadding(dp(24),dp(8),dp(24),dp(12)) }
            root.put(panel,MATCH,MATCH)
            panel.put(row().apply {
                put(label("Edensplit",23,700).apply { typeface = brand; letterSpacing = -.035f },0,weight=1f)
                put(label("Skip",17,500,MUTED,true).apply { tap { finish() } },48,44)
            })
            panel.put(row().apply {
                contentDescription = "Step " + (step+1) + " of 3"
                repeat(3) { i ->
                    put(View(context).apply { background = shape(if (i <= step) BLUE else FIELD,2) },
                        0,4,1f,left=if (i == 0) 0 else 6)
                }
            },top=14)

            val body = col().apply {
                gravity = Gravity.CENTER_VERTICAL
                setPadding(0,dp(20),0,dp(20))
            }
            panel.put(ScrollView(app).apply {
                isFillViewport = true
                isVerticalScrollBarEnabled = false
                addView(body)
            },MATCH,0,1f)
            fun title(first: String, second: String? = null) {
                body.put(label(first,34,700).apply { letterSpacing = -.033f },top=25)
                if (second != null) body.put(label(second,34,700,BLUE).apply { letterSpacing = -.033f })
            }
            fun explain(s: String) {
                body.put(label(s,17,400,MUTED).apply { setLineSpacing(dp(3).toFloat(),1f) },top=13)
            }
            fun card() = col().apply {
                background = shape(CARD,22)
                setPadding(dp(18),dp(18),dp(18),dp(18))
            }
            fun rule() = View(app).apply { setBackgroundColor(0x22ffffff) }
            when (step) {
                0 -> {
                    body.put(ImageView(app).apply {
                        setImageBitmap(illustration)
                        adjustViewBounds = true
                        maxHeight = dp(295)
                        if (animate) {
                            scaleX = .88f; scaleY = .88f; rotation = -7f
                            animate().scaleX(1f).scaleY(1f).rotation(0f).setDuration(420).start()
                        }
                    })
                    title("One bill.","Everyone’s share.")
                    explain("Split the cost of a dinner, a trip or a home. See who paid and what you owe, down to the cent.")
                }
                1 -> {
                    title("Who’s splitting?")
                    explain("You paid $48 for pizza. Tap a friend to include or leave them out of this practice bill.")
                    val bill = card()
                    bill.put(row().apply {
                        put(ImageView(app).apply { setImageBitmap(illustration) },36,24)
                        put(label("Pizza night",17,600),0,weight=1f,left=8)
                        put(label(money(48),17,600),WRAP)
                    })
                    bill.put(rule(),h=1,top=16)
                    for (name in listOf("You","Alex","Mia")) {
                        val included = name == "You" || name in friends
                        bill.put(row().apply {
                            minimumHeight = dp(52)
                            put(label(if (included) "✓" else "",15,700,INK,true).apply {
                                background = if (included) shape(if (name == "You") MUTED else BLUE,11)
                                    else shape(0,11).apply { setStroke(dp(2),BLUE) }
                            },22,22)
                            put(label(name,17,400,if (included) WHITE else MUTED),0,weight=1f,left=12)
                            put(label(if (included) money(share(48)) else "—"),WRAP)
                            if (name != "You") tap {
                                if (included) friends.remove(name) else friends.add(name)
                                renderStep(false)
                            }
                        })
                    }
                    bill.put(rule(),h=1)
                    bill.put(row().apply {
                        put(label("You’re owed",17,600,MINT),0,weight=1f)
                        put(label(money(48-share(48)),17,600,MINT),WRAP)
                    },top=16)
                    body.put(bill,top=24)
                }
                else -> {
                    title("The bill changed.","The original stays.")
                    explain("You spot a $6 discount. Edensplit keeps both entries in order and uses the corrected amount for balances.")
                    val history = card()
                    for (i in 1..2) history.put(row().apply {
                        put(label("#"+i,13,700,BLUE,true).apply { background = shape(FIELD,18) },36,36)
                        put(label(if (i == 1) "Pizza night" else "Correction",17,500),0,weight=1f,left=12)
                        put(label(money(if (i == 1) 48 else 42),17,400,if (i == 1) MUTED else WHITE).apply {
                            if (i == 1) paint.isStrikeThruText = true
                        },WRAP)
                    },top=if (i == 1) 0 else 14)
                    history.put(rule(),h=1,top=14)
                    history.put(row().apply {
                        put(label("Your new share",17,600,MINT),0,weight=1f)
                        put(label(money(share(42)),17,600,MINT),WRAP)
                    },top=14)
                    body.put(history,top=16)
                    body.put(View(app),h=3)
                    explain("Export your history anytime. An AI assistant can add expenses only if you give it access.")
                }
            }
            val primary = when(step) {
                0 -> "Try a split"
                1 -> "See the history"
                else -> if (canStart) "Create a group" else "Open Edensplit"
            }
            panel.put(row().apply {
                if (step > 0) put(icon("Back",WHITE).apply {
                    background = shape(FIELD,18)
                    tap { step--; renderStep() }
                },54,54)
                put(button(primary,true) {
                    if (step < 2) { step++; renderStep() }
                    else { finish(); if (canStart) groupForm() }
                },0,weight=1f,left=if(step > 0) 12 else 0)
            },top=10)
            if (canStart) panel.put(label("Join with a code",16,600,BLUE,true).apply {
                tap { finish(); joinGroup() }
            },h=44,top=8)
            if (animate) {
                body.alpha = .3f
                body.animate().alpha(1f).setDuration(190).start()
            }
        }
        tour.setOnKeyListener { _, key, event ->
            if (key != KeyEvent.KEYCODE_BACK) false else {
                if (event.action == KeyEvent.ACTION_UP) {
                    if (step > 0) { step--; renderStep() } else finish()
                }
                true
            }
        }
        tour.setOnCancelListener { finish() }
        renderStep()
        secure(tour)
    }
}
