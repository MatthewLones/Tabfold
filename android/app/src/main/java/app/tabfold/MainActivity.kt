package app.tabfold

import android.app.*
import android.content.Intent
import android.graphics.*
import android.graphics.drawable.GradientDrawable
import android.os.*
import android.view.*
import android.widget.*
import java.util.concurrent.Executors

class MainActivity : Widgets() {
    private lateinit var store: Store
    private val worker = Executors.newSingleThreadExecutor()
    private val timer = Handler(Looper.getMainLooper())
    private lateinit var stage: FrameLayout
    private var scroller: ScrollView? = null
    private var loaded = false
    private var busy = false
    private var refreshing = false
    private var offline = false
    private var selected = ""
    var books = emptyList<Group>()
        private set
    val current get() = books.find { it.id == selected } ?: books.find { !it.archived } ?: books.firstOrNull()
    private var page = 0
    private var inside = false
    var section = 0
    var query = ""
    var historySearch = ""
    var historyFilter = "All"
    var reversed = false
    var byBalance = false
    val photos = PhotoState()
    private var pendingExport: Pair<Group,Int>? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        if (Build.VERSION.SDK_INT >= 30) window.setDecorFitsSystemWindows(false)
        if (Build.VERSION.SDK_INT >= 33) {
            setRecentsScreenshotEnabled(false)
            onBackInvokedDispatcher.registerOnBackInvokedCallback(0) { goBack() }
        }
        val root = FrameLayout(this)
        insets(root)
        stage = FrameLayout(this)
        root.addView(stage)
        setContentView(root)
        protect(window)
        store = Store(this)
        task({
            load()
            current?.id.orEmpty()
        }) {
            selected = it
            loaded = true
            render()
            handleShortcut(intent)
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        if (loaded) handleShortcut(intent)
    }

    private fun handleShortcut(intent: Intent) {
        if (intent.action != "app.tabfold.ADD_EXPENSE") return
        intent.action = Intent.ACTION_MAIN
        val active = books.filterNot { it.archived }
        fun add(group: Group) {
            open(group)
            expenseForm(group)
        }
        when (active.size) {
            0 -> toast("Create or join a group first.")
            1 -> add(active.first())
            else -> choose("Add expense",active.map { glyph(it.symbol) + " " + it.name }) { add(active[it]) }
        }
    }

    private val poll = object : Runnable {
        override fun run() {
            if (loaded && (inside || page == 1)) refresh()
            timer.postDelayed(this,8000)
        }
    }

    override fun onResume() {
        super.onResume()
        timer.post(poll)
    }
    override fun onPause() {
        timer.removeCallbacks(poll)
        super.onPause()
    }
    override fun onDestroy() {
        worker.shutdown()
        super.onDestroy()
    }

    fun <T> task(work: Store.() -> T, done: (T) -> Unit) {
        if (busy) return toast("Please wait for the current operation.")
        busy = true
        val progress = Dialog(this).apply {
            setCancelable(false)
            setContentView(ProgressBar(this@MainActivity))
        }
        val show = Runnable { if (!isFinishing && !isDestroyed) secure(progress) }
        timer.postDelayed(show,350)
        worker.execute {
            val result = runCatching { store.work() }
            val snapshot = store.groups
            runOnUiThread {
                busy = false
                timer.removeCallbacks(show)
                if (isDestroyed || isFinishing) return@runOnUiThread
                progress.dismiss()
                books = snapshot
                result.fold(done) { error ->
                    val message = error.message ?: "Please try again."
                    if (!loaded) stage.addView(label(message,17,500,WHITE,true))
                    else toast(message)
                }
            }
        }
    }

    private fun refresh(manual: Boolean = false) {
        val g = current ?: return
        if (busy || refreshing || g.server == null) return
        refreshing = true
        worker.execute {
            val result = runCatching { store.refresh(g) }
            val snapshot = store.groups
            runOnUiThread {
                refreshing = false
                if (isDestroyed || isFinishing) return@runOnUiThread
                val changed = books != snapshot || offline != result.isFailure
                books = snapshot
                if (current?.id != g.id) return@runOnUiThread
                offline = result.isFailure
                if (manual) toast(if (offline) "Couldn’t refresh. Showing saved entries." else "Up to date")
                if (changed && (page == 1 || inside)) render(keep = true)
            }
        }
    }

    fun select(g: Group) {
        selected = g.id
        worker.execute { store.selected = g.id }
        historySearch = ""
        historyFilter = "All"
        reversed = false
        offline = false
        render()
        refresh()
    }

    fun open(g: Group) {
        inside = true
        section = 0
        query = ""
        byBalance = false
        select(g)
    }

    @Deprecated("Legacy Android back")
    override fun onBackPressed() = goBack()
    private fun goBack() {
        when {
            inside && query.isNotEmpty() -> query = ""
            inside -> inside = false
            page != 0 -> page = 0
            else -> { moveTaskToBack(true); return }
        }
        render()
    }

    private fun floatBottom(v: View, align: Int, bottom: Int, width: Int, height: Int) {
        stage.addView(v,FrameLayout.LayoutParams(if(width > 0) dp(width) else width,dp(height),
            Gravity.BOTTOM or align).apply { setMargins(dp(20),0,dp(20),dp(bottom)) })
    }

    fun render(keep: Boolean = false) {
        val scrollY = if (keep) scroller?.scrollY ?: 0 else 0
        val g = current
        if (g == null) inside = false
        stage.removeAllViews()
        val body = col().apply { setPadding(dp(20),dp(if (inside) 5 else 22),dp(20),dp(if (inside) 98 else 160)) }
        val scroll = object : ScrollView(this) {
            var start: Float? = null
            override fun dispatchTouchEvent(event: MotionEvent): Boolean {
                when (event.actionMasked) {
                    MotionEvent.ACTION_DOWN ->
                        start = event.y.takeIf { inside && g?.server != null && !canScrollVertically(-1) }
                    MotionEvent.ACTION_CANCEL -> start = null
                    MotionEvent.ACTION_UP -> {
                        val from = start
                        start = null
                        if (from != null && event.y - from > dp(88) && !canScrollVertically(-1)) refresh(true)
                    }
                }
                return super.dispatchTouchEvent(event)
            }
        }.apply {
            isVerticalScrollBarEnabled = false
            addView(body)
        }
        stage.addView(scroll)
        scroller = scroll
        if (scrollY > 0) scroll.post { scroll.scrollTo(0,scrollY) }
        if (offline && (inside || page == 1)) body.put(label("Offline · Showing saved entries",13,500,MUTED,true),h=32)
        if (inside && g != null) {
            groupHeader(body,g)
            when (section) {
                0 -> expenses(body,g)
                1 -> balances(body,g)
                else -> album(body,g)
            }
            if (!g.archived && section != 1) {
                floatBottom(View(this).apply { background = GradientDrawable(GradientDrawable.Orientation.TOP_BOTTOM,
                    intArrayOf(Color.TRANSPARENT,Color.BLACK)) },Gravity.CENTER_HORIZONTAL,0,MATCH,80)
                floatBottom(label(if(section == 0) "Add expense" else "Add photo",17,500,WHITE,true).apply {
                    background = shape(0xf51b1b1b.toInt()).apply { setStroke(dp(1),0xff3a3a3a.toInt()) }
                    setPadding(dp(19),0,dp(19),0)
                    tap { if (section == 0) expenseForm(g) else addPhoto(g) }
                },Gravity.CENTER_HORIZONTAL,12,WRAP,49)
            }
        } else {
            when(page) {
                0 -> {
                    groups(body)
                    floatBottom(icon("New group",WHITE).apply {
                        background = shape(0xff429cf4.toInt(),30)
                        tap { groupForm() }
                    },Gravity.END,80,54,54)
                }
                1 -> history(body)
                else -> profile(body)
            }
            val dock = row().apply {
                background = shape(0xf51b1b1b.toInt(),36).apply { setStroke(dp(1),0xff363636.toInt()) }
                setPadding(dp(4),dp(4),dp(4),dp(4))
            }
            listOf("Groups","History","Profile").forEachIndexed { i, text ->
                val color = if (i == page) 0xff52b4ff.toInt() else WHITE
                val item = col().apply {
                    gravity = Gravity.CENTER
                    put(if (i == 0) label("es",23,700,color,true).apply { typeface = brand }
                        else icon(text,color),32,27)
                    put(label(text,11,500,color,true))
                    if (i == page) background = shape(0xff3d3d3d.toInt(),30)
                    else tap { page = i; render(); if (i == 1) refresh() }
                }
                dock.put(item,0,MATCH,1f)
            }
            floatBottom(dock,Gravity.CENTER_HORIZONTAL,9,MATCH,62)
        }
        if (!keep) {
            body.alpha = .6f
            body.animate().alpha(1f).setDuration(145).start()
        }
    }

    private fun groupHeader(body: LinearLayout, g: Group) {
        val top = row()
        top.put(icon("Back",WHITE).apply { background = shape(CARD); tap { goBack() } },44,44)
        top.put(View(this),0,1,1f)
        top.put(row().apply {
            background = shape(0xff171717.toInt()).apply { setStroke(dp(1),0xff313131.toInt()) }
            if (section == 0) put(icon("Search",WHITE).apply { tap {
                sheet("Search expenses") { list,d ->
                    val field = input("Title, person or amount",query)
                    list.put(field)
                    list.put(button("Search",true) { query = field.text.toString().trim(); d.dismiss(); render() },top=16)
                }
            } },50,44)
            put(icon("More",WHITE).apply { tap { menu(g) } },48,44)
        },WRAP)
        body.put(top)
        body.put(label(glyph(g.symbol),43,400,WHITE,true),h=58,top=18)
        body.put(label(g.name,22,700,WHITE,true),top=6)
        body.put(segments(listOf("Expenses","Balances","Photos"),section) {
            section = it
            render()
        }.apply { background = shape(CARD) },top=18)
        if (query.isNotEmpty() && section == 0)
            body.put(button("$query   ×") { query = ""; render() },top=10)
    }

    private fun menu(g: Group) {
        val options = linkedMapOf<String,()->Unit>()
        if (g.server == null && !g.archived) options["Edit group"] = { groupForm(g) }
        options["History"] = { inside = false; page = 1; select(g) }
        options["Export history"] = { export(g) }
        if (g.server != null) {
            options["Refresh"] = { refresh(true) }
            options["Invitations"] = { invitations(g) }
            options["Agent access"] = { agents(g) }
        } else if (!g.archived) options["Share group"] = { shareGroup(g) }
        options[if (g.archived) "Restore group" else "Archive group"] = {
            task({ update(g.copy(archived = !g.archived)) }) { inside = false; page = 0; render() }
        }
        if (g.sample && g.server == null) options["Remove sample"] = {
            confirm("Remove sample?", "Remove this sample and its history from this phone?") {
                task({ remove(g); removeAlbum(g) }) { inside = false; page = 0; render() }
            }
        }
        choose(g.name,options.keys.toList()) { options.values.elementAt(it)() }
    }

    fun export(g: Group) {
        choose("Export full history",listOf("CSV spreadsheet","JSON archive")) { i ->
            pendingExport = g to i
            startActivityForResult(Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                addCategory(Intent.CATEGORY_OPENABLE)
                type = if (i == 0) "text/csv" else "application/json"
                putExtra(Intent.EXTRA_TITLE,"edensplit-" + g.name + if(i == 0) ".csv" else ".json")
            },501)
        }
    }

    @Deprecated("Platform result callback")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode,resultCode,data)
        if (requestCode != 501) return photoResult(requestCode,resultCode,data)
        val (g,i) = pendingExport ?: return
        pendingExport = null
        val uri = data?.data ?: return
        if (resultCode == RESULT_OK) task({
            checkNotNull(contentResolver.openOutputStream(uri,"wt")).bufferedWriter().use {
                it.write(if (i == 0) g.csv() else g.historyJSON())
            }
        }) { toast("History saved") }
    }
}
