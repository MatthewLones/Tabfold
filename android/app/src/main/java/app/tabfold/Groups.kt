package app.tabfold

import android.graphics.*
import android.view.*
import android.widget.*

fun MainActivity.icon(name: String, tint: Int): View = object : View(this) {
    init { contentDescription = name }
    private val ink = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        color = tint
        strokeCap = Paint.Cap.ROUND
        strokeJoin = Paint.Join.ROUND
    }
    override fun onDraw(c: Canvas) {
        c.translate(width/2f, height/2f)
        c.scale(resources.displayMetrics.density,resources.displayMetrics.density)
        ink.strokeWidth = 2f
        ink.style = Paint.Style.STROKE
        when (name) {
            "Back" -> {
                c.drawLine(3f,-8f,-5f,0f,ink)
                c.drawLine(-5f,0f,3f,8f,ink)
            }
            "Search" -> {
                c.drawCircle(-2f,-2f,7.5f,ink)
                c.drawLine(4f,4f,10f,10f,ink)
            }
            "More" -> {
                ink.style = Paint.Style.FILL
                for (x in -1..1) c.drawCircle(x*8f,0f,2f,ink)
            }
            "New group" -> {
                ink.strokeWidth = 3f
                c.drawLine(-10f,0f,10f,0f,ink)
                c.drawLine(0f,-10f,0f,10f,ink)
            }
            "Groups" -> {
                ink.style = Paint.Style.FILL
                c.drawCircle(6f,-4f,3.4f,ink)
                c.drawRoundRect(6f,1f,13f,8f,3f,3f,ink)
                c.drawCircle(-4f,-5f,4.3f,ink)
                c.drawRoundRect(-13f,1f,4f,9f,5f,5f,ink)
            }
            "History" -> {
                c.drawArc(-9f,-9f,9f,9f,180f,318f,false,ink)
                c.drawLine(-12f,-2f,-9f,1f,ink)
                c.drawLine(-9f,1f,-6f,-2f,ink)
                c.drawLine(0f,-5f,0f,0f,ink)
                c.drawLine(0f,0f,3f,3f,ink)
            }
            "Profile" -> {
                ink.style = Paint.Style.FILL
                c.drawCircle(0f,0f,10.5f,ink)
                ink.color = 0xff252525.toInt()
                c.drawCircle(0f,-3f,3.5f,ink)
                c.drawOval(-6f,1.5f,6f,8.5f,ink)
                ink.color = tint
            }
            "Switch group" -> {
                c.drawLine(-8f,-4f,8f,-4f,ink)
                c.drawLine(4f,-8f,8f,-4f,ink)
                c.drawLine(4f,0f,8f,-4f,ink)
                c.drawLine(-8f,4f,8f,4f,ink)
                c.drawLine(-8f,4f,-4f,0f,ink)
                c.drawLine(-8f,4f,-4f,8f,ink)
            }
            "Export history" -> {
                c.drawPath(Path().apply {
                    moveTo(-4f,-2f); lineTo(-8f,-2f); lineTo(-8f,9f)
                    lineTo(8f,9f); lineTo(8f,-2f); lineTo(4f,-2f)
                    moveTo(-4f,-6f); lineTo(0f,-10f); lineTo(4f,-6f)
                    moveTo(0f,-10f); lineTo(0f,3f)
                },ink)
            }
            "Receipt" -> {
                ink.strokeWidth = 1.6f
                c.drawRoundRect(-10f,-6f,10f,8f,2f,2f,ink)
                c.drawLine(-3f,-8f,3f,-8f,ink)
                c.drawCircle(0f,1f,4f,ink)
            }
        }
    }
}

fun MainActivity.groups(body: LinearLayout) {
    body.put(row().apply {
        put(label("Edensplit",34,700).apply {
            typeface = brand
            letterSpacing = -.035f
        },0,weight=1f)
        if (books.isNotEmpty()) put(icon("New group",WHITE).apply {
            background = shape(PRIMARY,15)
            tap { groupForm() }
        },44,44)
    },h=WRAP)
    body.put(View(this),h=10)
    if (books.isEmpty()) {
        body.put(col().apply {
            background = shape(CARD,22)
            setPadding(dp(18),dp(18),dp(18),dp(18))
            put(label("Your first group",22,700))
            put(label("Start with a home, a trip or a night out. Add friends whenever you’re ready.",17,400,MUTED),top=12)
            put(button("Create a group",true) { groupForm() },top=20)
        },top=14)
    }
    for (archived in listOf(false,true)) {
        if (archived) body.put(label(if (books.isEmpty()) "Join a group" else "Join with a code",16,600,BLUE,true).apply {
            tap { joinGroup() }
        },h=48,top=14)
        val visible = books.filter { it.archived == archived }
        if (archived && visible.isNotEmpty()) body.put(label("Archived",22,700),top=26)
        for (g in visible) {
            val net = g.mine
            val tint = if (net == 0L) MUTED else if (net > 0) MINT else RED
            val count = if (g.people.size == 1) "Just you" else g.people.size.toString() + " people"
            body.put(col().apply {
                background = shape(CARD,22)
                setPadding(dp(18),dp(18),dp(18),dp(18))
                put(row().apply {
                    put(label(glyph(g.symbol),30,center=true).apply { background = shape(FIELD,16) },52,52)
                    put(col().apply {
                        put(label(g.name,19,700))
                        put(label(count + "  ·  " + g.currency + if (g.server == null) "" else "  ·  Shared",13,500,MUTED),top=4)
                    },0,weight=1f,left=13)
                    put(label("›",23,500,MUTED,true),16,left=8)
                })
                put(View(context).apply { setBackgroundColor(0x14ffffff) },h=1,top=15)
                put(row().apply {
                    put(label("Total",14,400,MUTED),WRAP)
                    put(label(g.money(g.total),14,700),0,weight=1f,left=7)
                    val foot = if (g.entries.isEmpty()) "No entries yet" else g.balanceLabel
                    put(label(foot + if (net == 0L) "" else "  " + g.money(kotlin.math.abs(net)),14,600,tint).apply {
                        gravity = Gravity.END
                    },0,weight=1.55f,left=6)
                },top=15)
                tap { open(g) }
            },top=14)
        }
    }
}

fun MainActivity.pickIcon(keys: List<String>, chosen: (String) -> Unit) {
    sheet("Choose icon") { body,d ->
        if (keys != Group.icons) body.put(button("Automatic") { chosen(""); d.dismiss() },top=6)
        keys.chunked(5).forEach { part ->
            body.put(row().apply {
                repeat(5) { i ->
                    val key = part.getOrNull(i)
                    put(label(key?.let(::glyph).orEmpty(),32,center=true).apply {
                        if (key != null) tap { chosen(key); d.dismiss() }
                    },0,60,1f)
                }
            })
        }
    }
}

fun MainActivity.groupForm(g: Group? = null) {
    sheet(if (g == null) "New group" else "Edit group") { body,d ->
        var badge = g?.symbol ?: "house.fill"
        var currency = g?.currency ?: "CAD"
        val title = input("Group name",g?.name.orEmpty())
        val me = input("Your name",g?.me.orEmpty())
        val others = input("Names separated by commas")
        body.put(row().apply {
            put(label(glyph(badge),32,center=true).apply {
                background = shape(FIELD,30)
                tap { pickIcon(Group.icons) { badge = it; text = glyph(it) } }
            },58,58)
            put(title,0,weight=1f,left=10)
        })
        if (g == null) {
            body.put(label("Currency",17,600),top=24,left=16)
            body.put(label("$currency   ⌄",16,600,BLUE,true).apply {
                background = shape(FIELD)
                tap {
                    choose("Currency",currencies) { index ->
                        currency = currencies[index]
                        text = "$currency   ⌄"
                    }
                }
            },h=52,top=8)
            body.put(label("You",17,600),top=20,left=16)
            body.put(me,top=8)
        }
        body.put(label(if (g == null) "Other people (optional)" else "People",17,600),top=20,left=16)
        if (g != null) {
            body.put(label(g.people.joinToString(),16,400,MUTED),top=10,left=16)
            body.put(label("New people won’t be added to past bills.",13,400,MUTED),top=8,left=16)
        }
        body.put(others,top=10)
        body.put(button(if (g == null) "Create group" else "Save changes",true) {
            val name = title.text.toString().trim()
            val owner = me.text.toString().trim()
            val people = (g?.people ?: listOf(owner)) +
                others.text.split(',').map { it.trim() }.filter { it.isNotBlank() }
            val group = g?.copy(name=name,people=people,icon=badge)
                ?: Group(name=name,currency=currency,people=people,me=owner,icon=badge)
            task({ update(group) }) { d.dismiss(); open(group) }
        },top=26)
    }
}
