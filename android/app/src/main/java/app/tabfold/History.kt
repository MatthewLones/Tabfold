package app.tabfold

import android.graphics.Paint
import android.text.Editable
import android.text.TextUtils
import android.text.TextWatcher
import android.view.Gravity
import android.view.View
import android.widget.LinearLayout
import android.widget.TextView
import java.time.Instant
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle

private val billIcons = mapOf(
    "coffee" to "cup.and.saucer.fill", "taxi" to "car.fill", "uber" to "car.fill",
    "grocer" to "cart.fill", "apart" to "house.fill", "rent" to "house.fill",
    "hotel" to "bed.double.fill", "dinner" to "fork.knife", "lunch" to "takeoutbag.and.cup.and.straw.fill",
    "pizza" to "fork.knife", "breakfast" to "fork.knife", "beer" to "wineglass.fill",
    "gas" to "fuelpump.fill", "train" to "train.side.front.car", "flight" to "airplane",
    "utilities" to "lightbulb.fill", "museum" to "ticket.fill"
)

private fun Entry.iconName(): String {
    if (icon != null && icon in glyphs) return icon
    if (kind == "Income") return "transfer"
    if (recipient != null) return "arrow.uturn.left"
    val words = title.lowercase()
    return billIcons.entries.firstOrNull { it.key in words }?.value ?: "creditcard.fill"
}

private fun Entry.localTime() = Instant.ofEpochSecond(date.toLong()).atZone(ZoneId.systemDefault())
private val dateLabel = DateTimeFormatter.ofLocalizedDate(FormatStyle.MEDIUM)
private val filters = listOf("All", "Bills", "Income", "Transfers", "Edits")

private fun TextView.linesAtMost(count: Int): TextView = apply {
    maxLines = count
    ellipsize = TextUtils.TruncateAt.END
}

private fun MainActivity.entryRow(g: Group, e: Entry, old: Boolean = false, inSheet: Boolean = false): LinearLayout {
    val card = row().apply {
        gravity = Gravity.CENTER_VERTICAL
        minimumHeight = dp(66)
        background = shape(if (inSheet) FIELD else CARD, 17)
        setPadding(dp(14), dp(11), dp(14), dp(11))
        if (old) alpha = 0.68f
    }
    card.put(label(glyph(e.iconName()), 21, center = true).apply {
        background = shape(0x0fffffff, 12)
    }, 38, 38)
    val info = col()
    val name = if (e.recipient != null && e.kind != "Transfer") "Reimbursement" else e.title
    val title = label(name + if (e.agent) " ✨" else "", 16, 600).linesAtMost(2)
    if (old) title.paintFlags = title.paintFlags or Paint.STRIKE_THRU_TEXT_FLAG
    info.put(title)
    val prefix = when {
        e.kind == "Income" -> "Received by "
        e.recipient != null -> "Transferred by "
        else -> "Paid by "
    }
    val by = prefix + e.payer + if (e.payer == g.me) " (me)" else ""
    info.put(label(by, 13, 400, MUTED).linesAtMost(2), top = 2)
    if (old) info.put(label("Previous version", 12, 400, MUTED))
    else if (e.replaces != null) info.put(label("Edited", 12, 400, BLUE))
    card.put(info, 0, weight = 1f, left = 10)
    val income = e.kind == "Income"
    val amount = (if (income) "+" else "") + g.money(e.amount)
    card.put(label(amount, if (amount.length > 11) 14 else 17, 700, if (income) MINT else WHITE),
        WRAP, left = 8)
    return card
}

private fun Group.matches(e: Entry, search: String, record: LedgerRecord? = null): Boolean {
    if (search.isEmpty()) return true
    val fields = listOfNotNull(e.title, e.payer, e.author, e.recipient, record?.kind,
        record?.let { "#${it.sequence}" }) + e.shares.keys
    if (fields.joinToString(" ").contains(search, ignoreCase = true)) return true
    return search.any { !it.isLetter() } && money(e.amount).contains(search, ignoreCase = true)
}

// Keep large histories navigable without inflating the entire ledger in a ScrollView.
private fun <T> MainActivity.appendPages(body: LinearLayout, items: List<T>, add: (T) -> Unit) {
    var next = 0
    fun page() {
        val end = minOf(next + 50, items.size)
        while (next < end) add(items[next++])
        if (next < items.size) {
            val more = button("Show more") {
                body.removeViewAt(body.childCount - 1)
                page()
            }
            body.put(more, top = 14)
        }
    }
    page()
}

fun MainActivity.ledgerBar(fraction: Double, tint: Int): View = row().apply {
    background = shape(0x1fffffff, 4)
    val filled = fraction.toFloat().coerceIn(0f, 1f)
    if (filled > 0f) put(View(this@ledgerBar).apply { background = shape(tint, 4) }, 0, MATCH, filled)
    if (filled < 1f) put(View(this@ledgerBar), 0, MATCH, 1f - filled)
}

private fun MainActivity.expenseSummary(g: Group): View {
    val total = g.total
    val share = g.share
    val summary = col().apply {
        background = shape(CARD, 20)
        setPadding(dp(18), dp(18), dp(18), dp(18))
    }
    val totals = row().apply { gravity = Gravity.BOTTOM }
    for ((name, amount) in listOf("Group total" to total, "Your share" to share)) {
        val personal = name == "Your share"
        val alignment = if (personal) Gravity.END else Gravity.START
        val block = col()
        block.put(label(name, 13, 500, MUTED).apply { gravity = alignment })
        val value = g.money(amount)
        val size = when {
            value.length > 12 -> 15
            value.length > 9 -> 18
            personal -> 22
            else -> 28
        }
        block.put(label(value, size, 700, if (personal) BLUE else WHITE).apply {
            gravity = alignment
        }, top = 4)
        totals.put(block, 0, weight = 1f, left = if (personal) 12 else 0)
    }
    summary.put(totals)
    if (total > 0 && share in 0L..total) summary.put(ledgerBar(share.toDouble() / total, BLUE), h = 6, top = 14)
    return summary
}

fun MainActivity.expenses(body: LinearLayout, g: Group, person: String? = null) {
    if (person == null && query.isEmpty()) {
        body.put(expenseSummary(g), top = 18)
        if (g.people.size == 1 && !g.archived) {
            body.put(button("Add person") {
                if (g.server == null) groupForm(g) else invitations(g)
            }, top = 12)
        }
    }
    val search = if (person == null) query.trim() else ""
    val days = g.active.asReversed().filter { e ->
        (person == null || e.payer == person || e.recipient == person || person in e.shares) &&
            g.matches(e, search)
    }.groupBy { it.localTime().toLocalDate() }.toSortedMap(reverseOrder())
    if (days.isEmpty()) {
        body.put(label(if (search.isEmpty()) "No entries yet" else "No matches", 18, 600, MUTED, true), top = 45)
        return
    }
    val list = col()
    body.put(list)
    var previousDay = ""
    var group = col()
    appendPages(list, days.values.flatten()) { e ->
        val day = dateLabel.format(e.localTime())
        if (day != previousDay) {
            list.put(label(day, 13, 600, MUTED), top = if (list.childCount == 0) 16 else 18)
            group = col().apply { background = shape(if (person != null) FIELD else CARD, 17) }
            list.put(group, top = 8)
        } else {
            group.put(View(this).apply { setBackgroundColor(0x17ffffff) }, h = 1, left = 62)
        }
        val card = entryRow(g, e, inSheet = person != null)
        card.tap { detail(g, e) }
        group.put(card)
        previousDay = day
    }
}

private fun LedgerRecord.matchesFilter(filter: String) = when (filter) {
    "Bills" -> entry.recipient == null && entry.kind != "Income"
    "Income" -> entry.kind == "Income"
    "Transfers" -> entry.recipient != null
    "Edits" -> replacesSequence != null || replacedBySequence != null
    else -> true
}

fun MainActivity.history(body: LinearLayout) {
    body.put(label("History", 34, 700).apply { letterSpacing = -0.04f }, top = 20)
    val g = current
    if (g == null) {
        body.put(label("No groups yet", 20, 700, WHITE, true), top = 50)
        body.put(label("Your expenses and payments will appear here.", 15, 400, MUTED, true), top = 8)
        return
    }
    val header = row()
    val group = row().apply { gravity = Gravity.CENTER_VERTICAL }
    group.put(label(glyph(g.symbol), 35, center = true), 43)
    group.put(label(g.name, 16, 600).linesAtMost(1), 0, weight = 1f, left = 8)
    group.put(label("›", 21, 700, MUTED), WRAP, left = 8)
    group.tap { open(g) }
    header.put(group, 0, 48, weight = 1f)
    val switch = icon("Switch group", WHITE).apply { background = shape(CARD) }
    switch.tap {
        val groups = books
        choose("Switch group", groups.map { (if (it.id == g.id) "✓ " else "") + glyph(it.symbol) + " " + it.name }) { index ->
            val target = groups[index]
            if (target.id != g.id) select(target)
        }
    }
    header.put(switch, 44, 44, left = 10)
    val share = icon("Export history", WHITE).apply { background = shape(CARD) }
    share.tap { export(g) }
    header.put(share, 44, 44, left = 10)
    body.put(header, top = 20)
    val field = input("Find a bill or payer", historySearch)
    body.put(field, top = 12)
    val controls = col()
    val results = col()
    body.put(controls, top = 12)
    body.put(results)
    fun refresh() {
        results.removeAllViews()
        val search = historySearch.trim()
        val records = if (reversed) g.records.asReversed() else g.records
        val events = records.filter { it.matchesFilter(historyFilter) && g.matches(it.entry, search, it) }
        if (events.isEmpty()) {
            results.put(label(if (g.entries.isEmpty()) "No entries yet" else "No matches", 18, 600, MUTED, true), top = 30)
        }
        appendPages(results, events) { record ->
            val e = record.entry
            val item = col()
            val meta = row().apply { setPadding(dp(6), 0, dp(6), 0) }
            meta.put(label("#${record.sequence}  ·  ${dateLabel.format(e.localTime())}", 12, 600, MUTED), WRAP)
            val author = "By " + e.author + if (e.agent) " via agent" else ""
            meta.put(label(author, 12, 600, MUTED).linesAtMost(1).apply { gravity = Gravity.END }, 0, weight = 1f, left = 5)
            item.put(meta)
            item.put(entryRow(g, e, record.replacedBySequence != null), top = 6)
            item.tap { detail(g, e) }
            results.put(item, top = 14)
        }
    }
    fun filtersAndOrder() {
        controls.removeAllViews()
        controls.put(segments(filters, filters.indexOf(historyFilter).coerceAtLeast(0)) {
            historyFilter = filters[it]
            filtersAndOrder()
            refresh()
        })
        val order = row()
        order.put(label(if (reversed) "Most recent first" else "Order added", 13, 600, BLUE), 0, weight = 1f)
        order.put(label(if (reversed) "↑" else "↓", 17, 600, BLUE), WRAP)
        order.tap {
            reversed = !reversed
            filtersAndOrder()
            refresh()
        }
        controls.put(order, h = 44, top = 8)
    }
    filtersAndOrder()
    refresh()
    field.addTextChangedListener(object : TextWatcher {
        override fun beforeTextChanged(s: CharSequence?, start: Int, count: Int, after: Int) {}
        override fun onTextChanged(s: CharSequence?, start: Int, before: Int, count: Int) {}
        override fun afterTextChanged(s: Editable?) {
            historySearch = s?.toString().orEmpty()
            refresh()
        }
    })
}

fun MainActivity.detail(g: Group, e: Entry) {
    val record = g.records.firstOrNull { it.id == e.id } ?: return
    sheet("${record.kind} #${record.sequence}") { body, dialog ->
        body.put(entryRow(g, e, inSheet = true), top = 18)
        body.put(label("Recorded by " + e.author + if (e.agent) " via agent" else "", 16, 400, MUTED), top = 18)
        val date = e.localTime().format(DateTimeFormatter.ofLocalizedDate(FormatStyle.LONG))
        body.put(label("Dated $date", 14), top = 18)
        e.recordedAt?.let {
            val added = Instant.ofEpochSecond(it.toLong()).atZone(ZoneId.systemDefault())
            body.put(label("Added " + added.format(DateTimeFormatter.ofLocalizedDateTime(FormatStyle.MEDIUM)), 14), top = 8)
        }
        e.recipient?.let { body.put(label("${e.payer} → $it", 14), top = 8) }
        record.replacesSequence?.let { body.put(label("Corrects #$it", 14), top = 8) }
        record.replacedBySequence?.let { body.put(label("Corrected by #$it", 14), top = 8) }
        if (e.originalCurrency != null && e.originalAmount != null) {
            val original = g.copy(currency = e.originalCurrency).money(e.originalAmount)
            body.put(label("Original amount $original ${e.originalCurrency}"), top = 18)
        }
        receipts(body, g, e)
        if (e.shares.isNotEmpty()) body.put(label("Original split", 16, 700), top = 18)
        for (person in g.people) {
            val share = e.shares[person] ?: continue
            val line = row()
            line.put(label(g.label(person)), 0, weight = 1f)
            line.put(label(g.money(share)), WRAP)
            body.put(line, top = 14)
        }
        val balances = col()
        val caption = "Balances after #${record.sequence}"
        val toggle = label("$caption  ⌄", 15, 600, BLUE, true).apply {
            background = shape(FIELD)
            minimumHeight = dp(52)
        }
        toggle.tap {
            val expanded = balances.visibility == View.VISIBLE
            if (!expanded && balances.childCount == 0) {
                val net = g.balancesAfter(record.sequence)
                for (person in g.people) {
                    val line = row()
                    line.put(label(person, 14, 600), 0, weight = 1f)
                    line.put(label(g.money(net.getValue(person)), 14, 600), WRAP)
                    balances.put(line, top = 10)
                }
            }
            balances.visibility = if (expanded) View.GONE else View.VISIBLE
            toggle.text = if (expanded) "$caption  ⌄" else "$caption  ⌃"
        }
        balances.visibility = View.GONE
        body.put(toggle, top = 18)
        body.put(balances)
        record.replacesSequence?.let {
            val original = g.records[it - 1].entry
            body.put(label("Previous version", 17, 600), top = 18)
            val card = entryRow(g, original, old = true, inSheet = true)
            card.tap {
                dialog.dismiss()
                detail(g, original)
            }
            body.put(card, top = 10)
        }
        if (record.replacedBySequence != null) {
            body.put(label("Replaced by a correction", 16, 400, MUTED), top = 18)
        } else if (!g.archived && e.recipient == null) {
            body.put(button("Edit expense") {
                dialog.dismiss()
                expenseForm(g, e)
            }.apply { background = shape(FIELD) }, top = 18)
        }
    }
}
