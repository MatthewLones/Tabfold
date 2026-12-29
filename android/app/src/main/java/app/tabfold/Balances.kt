package app.tabfold

import android.text.SpannableString
import android.text.Spanned
import android.text.TextUtils
import android.text.style.ForegroundColorSpan
import android.text.style.RelativeSizeSpan
import android.text.style.StyleSpan
import android.graphics.Typeface
import android.view.View
import android.widget.LinearLayout
import java.text.Collator
import java.util.UUID
import kotlin.math.abs

private fun Entry.involves(person: String) = person == payer || person == recipient
private fun Group.memberName(person: String) = if (person == me) "$person (me)" else person

fun MainActivity.balances(body: LinearLayout, g: Group) {
    val canSettle = !g.archived && g.payments.isNotEmpty()
    val summary = col().apply {
        background = shape(CARD, 20)
        setPadding(dp(18), dp(18), dp(18), dp(18))
    }
    val info = col()
    val title = if (g.mine == 0L) "You’re settled up" else "${g.balanceLabel} ${g.money(abs(g.mine))}"
    info.put(label("Your balance", 13, 500, MUTED))
    info.put(label(title, if (title.length > 21) 20 else 25, 700, if (g.mine < 0) RED else MINT), top = 5)
    val own = g.payments.filter { it.involves(g.me) }
    if (own.isNotEmpty()) {
        val names = own.joinToString(", ") { if (g.mine > 0) it.payer else it.recipient.orEmpty() }
        info.put(label((if (g.mine > 0) "From " else "To ") + names, 14, 400, MUTED).apply {
            maxLines = 2
            ellipsize = TextUtils.TruncateAt.END
        }, top = 5)
    }
    summary.put(info)
    if (canSettle) {
        info.tap { reimbursements(g) }
        summary.put(row().apply {
            background = shape(0x1f83aeff, 13)
            minimumHeight = dp(46)
            setPadding(dp(14), 0, dp(14), 0)
            put(label("View reimbursements", 15, 600, BLUE), 0, weight = 1f)
            put(label("→", 20, 600, BLUE), WRAP)
            tap { reimbursements(g) }
        }, top = 14)
    }
    body.put(summary, top = 18)

    val heading = row()
    heading.put(label("Everyone", 17, 600), 0, weight = 1f)
    heading.put(label(if (byBalance) "abc" else "↑↓", if (byBalance) 16 else 20, 600, BLUE, true).apply {
        contentDescription = if (byBalance) "Sort by name" else "Sort by balance"
        tap {
            byBalance = !byBalance
            render(keep = true)
        }
    }, 44, 44)
    body.put(heading, top = 12)

    val names = Collator.getInstance().apply { strength = Collator.SECONDARY }
    val roster = g.people.sortedWith { a, b ->
        val order = if (byBalance) g.balances.getValue(b).compareTo(g.balances.getValue(a)) else 0
        if (order != 0) order else names.compare(a, b)
    }
    val peak = maxOf(1L, g.balances.values.maxOfOrNull { abs(it) } ?: 0L)
    val members = col().apply { background = shape(CARD, 20) }
    for (person in roster) {
        val value = g.balances.getValue(person)
        val card = row().apply {
            setPadding(dp(14), dp(14), dp(14), dp(14))
            tap { memberBalances(g, person) }
        }
        val initials = person.split(' ').filter(String::isNotEmpty).take(2).joinToString("") {
            it.substring(0, it.offsetByCodePoints(0, 1))
        }.uppercase()
        val color = when {
            value < 0 -> RED
            value > 0 -> MINT
            else -> MUTED
        }
        card.put(label(initials, 14, 700, color, true).apply {
            background = shape((color and 0x00ffffff) or 0x1f000000)
        }, 38, 38)
        val line = row()
        line.put(label(g.memberName(person),16,500).apply {
            maxLines = 2
            ellipsize = TextUtils.TruncateAt.END
        }, 0, weight = 1f)
        val amount = (if (value > 0L) "+" else "") + g.money(value)
        line.put(label(amount, if (amount.length > 12) 14 else 17, 700, color), WRAP, left = 6)
        card.put(col().apply {
            put(line)
            put(ledgerBar(abs(value).toDouble() / peak, color), h = 6, top = 8)
        }, 0, weight = 1f, left = 10)
        if (members.childCount > 0) members.put(View(this).apply { setBackgroundColor(0x17ffffff) }, h = 1, left = 62)
        members.put(card)
    }
    body.put(members)
}

private fun MainActivity.memberBalances(g: Group, person: String) {
    val paid = g.expenses.sumOf { if (it.payer == person) it.amount * it.sign else 0L }
    val cost = g.expenses.sumOf { (it.shares[person] ?: 0L) * it.sign }
    sheet(person) { body, _ ->
        body.put(label("Paid ${g.money(paid)}  ·  Share ${g.money(cost)}", 13, 400, MUTED))
        expenses(body, g, person)
    }
}

private fun Group.summary(item: Entry) =
    "${item.payer} owes ${item.recipient.orEmpty()} ${money(item.amount)} $currency"

private fun MainActivity.reimbursements(g: Group) {
    val (own, others) = g.payments.partition { it.involves(g.me) }
    sheet("Reimbursements") { body, dialog ->
        body.put(label(g.balanceLabel, 14, 500, MUTED), top = 12)
        body.put(label(g.money(abs(g.mine)), 28, 700, if (g.mine < 0) RED else MINT), top = 5)
        fun add(item: Entry) {
            // Keep the ID stable if a response gets lost and the same payment is retried.
            var attempt: Entry? = null
            val card = paymentCard(g, item) {
                val message = "${item.payer} paid ${item.recipient} ${g.money(item.amount)}. " +
                    "This records the payment without moving money."
                confirm("Record payment?", message) {
                    val event = attempt ?: item.copy(
                        id = UUID.randomUUID().toString(), date = System.currentTimeMillis() / 1000.0
                    ).also { attempt = it }
                    task({ post(event, g) }) {
                        dialog.dismiss()
                        render(keep = true)
                    }
                }
            }
            body.put(card, top = 10)
        }
        own.forEach(::add)
        if (others.isNotEmpty()) {
            body.put(label("Others", 17, 600), top = 26)
            others.forEach(::add)
        }
        footer(body, button("Share with your friends", true) {
            shareText(g.name + "\n" + g.payments.joinToString("\n") { g.summary(it) })
        })
    }
}

private fun MainActivity.paymentCard(g: Group, item: Entry, markPaid: () -> Unit): LinearLayout {
    val card = col().apply {
        background = shape(FIELD, 18)
        setPadding(dp(16), dp(16), dp(16), dp(16))
    }
    val from = g.memberName(item.payer)
    val to = g.memberName(item.recipient.orEmpty())
    val title = SpannableString("$from owes $to").apply {
        val style = Spanned.SPAN_EXCLUSIVE_EXCLUSIVE
        setSpan(StyleSpan(Typeface.BOLD), 0, from.length, style)
        setSpan(StyleSpan(Typeface.BOLD), length - to.length, length, style)
        setSpan(ForegroundColorSpan(MUTED), from.length, length - to.length, style)
        setSpan(RelativeSizeSpan(0.8f), from.length, length - to.length, style)
    }
    card.put(label("", 17).apply { text = title })
    card.put(label(g.money(item.amount), 22, 700, WHITE), top = 8)
    val actions = row()
    fun action(text: String, primary: Boolean, onClick: () -> Unit) {
        val area = col().apply {
            tap(onClick)
            contentDescription = text + ". " + g.summary(item)
        }
        area.put(label(text, 13, 700, if (primary) WHITE else BLUE, true).apply {
            background = shape(if (primary) PRIMARY else 0x1f83aeff, 12)
            minimumHeight = dp(44)
            setPadding(dp(3), dp(4), dp(3), dp(4))
        })
        actions.put(area, 0, weight = 1f, left = if (primary) 0 else 8)
    }
    action("Mark as paid", true, markPaid)
    action(if (item.payer == g.me) "Invite to see balance" else "Invite to reimburse", false) {
        shareText(g.name + "\n" + g.summary(item))
    }
    card.put(actions, top = 14)
    return card
}
