package app.tabfold

import android.app.DatePickerDialog
import android.text.*
import android.view.*
import android.widget.*
import java.io.File
import java.math.BigDecimal
import java.text.DateFormat
import java.util.*

private fun EditText.watch(changed: () -> Unit) {
    addTextChangedListener(object : TextWatcher {
        override fun beforeTextChanged(s: CharSequence?, start: Int, count: Int, after: Int) {}
        override fun onTextChanged(s: CharSequence?, start: Int, before: Int, count: Int) {}
        override fun afterTextChanged(s: Editable?) = changed()
    })
}

private fun Long?.decimal() = this?.let { BigDecimal.valueOf(it,2).toPlainString() }.orEmpty()
private fun EditText.amount() = parseCents(text.toString()) ?: 0L

fun MainActivity.expenseForm(g: Group, prior: Entry? = null) {
    val modes = if (prior == null && g.people.size > 1) listOf("Expense","Income","Transfer") else listOf("Expense","Income")
    val entryID = UUID.randomUUID().toString()
    var index = if (prior?.kind == "Income") 1 else 0
    var payer = prior?.payer ?: g.me
    var recipient = g.people.firstOrNull { it != payer }
    var currency = prior?.originalCurrency ?: g.currency
    var badge = prior?.icon
    var receipt: File? = null
    val date = Calendar.getInstance()
    if (prior != null) date.timeInMillis = (prior.date * 1000).toLong()
    val included = (prior?.shares?.keys ?: g.people).toMutableSet()
    fun members() = g.people.filter { it in included }
    var exact = prior != null && prior.shares != Entry.divide(prior.amount,members())
    fun titleText() = (if (prior == null) "Add " else "Edit ") + modes[index].lowercase()
    sheet(titleText()) { body,dialog ->
        fun moneyField(value: Long?) = input("0.00",value.decimal()).apply {
            inputType = InputType.TYPE_CLASS_NUMBER or InputType.TYPE_NUMBER_FLAG_DECIMAL
            filters = arrayOf(InputFilter.LengthFilter(12))
        }
        val title = input("E.g. Drinks",prior?.title.orEmpty())
        val price = moneyField(prior?.originalAmount ?: prior?.amount)
        val converted = moneyField(prior?.takeIf { it.originalAmount != null }?.amount)
        val amounts = g.people.associateWith { moneyField(prior?.shares?.get(it)) }
        val labels = g.people.associateWith { label("",17,700) }
        val save = button("",true) {}
        val mode = col()
        val foreign = col()
        val split = col()
        val payerTitle = label("",17,600)
        val payerView = label("",16,400,WHITE,true)
        val currencyView = label("",15,600,WHITE,true)
        fun total() = if (currency == g.currency) price.amount() else converted.amount()
        fun shares(): Map<String,Long> = when {
            index == 2 -> emptyMap()
            exact -> members().associateWith { parseCents(amounts.getValue(it).text.toString()) ?: -1L }
            else -> Entry.divide(total(),members())
        }
        fun update() {
            val parts = shares()
            if (!exact) labels.forEach { (p,view) -> view.text = g.money(parts[p] ?: 0L) }
            val valid = total() > 0 && price.amount() > 0 && title.text.trim().length <= 100 &&
                if (index == 2) recipient != null && payer != recipient
                else title.text.isNotBlank() && parts.values.all { it >= 0L } && parts.values.sum() == total()
            save.isEnabled = valid
            save.alpha = if (valid) 1f else .48f
        }
        fun showSplit() {
            split.removeAllViews()
            if (index == 2) {
                split.put(label("To",17,600),left=20)
                split.put(label("$recipient  ⌄",17,center=true).apply {
                    background = shape(FIELD,30)
                    tap {
                        val choices = g.people.filter { it != payer }
                        choose("To",choices) { recipient = choices[it]; showSplit(); update() }
                    }
                },h=54,top=8)
                return
            }
            split.put(row().apply {
                put(label("Split",17,600),0,weight=1f,left=20)
                put(label(if (exact) "Exact amounts  ⌄" else "Equally  ⌄",16,400,MUTED).apply {
                    setPadding(dp(8),0,dp(15),0)
                    tap {
                        choose("Split",listOf("Equally","Exact amounts")) {
                            exact = it == 1
                            showSplit()
                            update()
                        }
                    }
                },WRAP,38)
            })
            val box = col().apply {
                background = shape(FIELD,26)
                setPadding(dp(19),0,dp(19),0)
            }
            g.people.sortedBy { it.lowercase() }.forEachIndexed { i,p ->
                if (i != 0) box.put(View(this).apply { setBackgroundColor(0xff414143.toInt()) },h=1)
                val line = row().apply { minimumHeight = dp(54) }
                val on = p in included
                val check = label(if (on) "✓" else "",15,700,WHITE,true).apply {
                    background = shape(if (on) BLUE else 0xff535355.toInt())
                    contentDescription = if (on) "Included" else "Excluded"
                }
                line.put(check,22,22)
                line.put(label(p,16,400,if (on) WHITE else MUTED),0,weight=1f,left=14)
                val value = if (exact && on) amounts.getValue(p) else labels.getValue(p)
                (value.parent as? ViewGroup)?.removeView(value)
                if (exact && on) {
                    value.gravity = Gravity.END or Gravity.CENTER_VERTICAL
                    value.setPadding(0,0,0,0)
                    line.put(value,102,50)
                } else {
                    if (exact) value.text = "—"
                    line.put(value,WRAP)
                }
                line.tap {
                    if (!included.remove(p)) included.add(p)
                    showSplit()
                    update()
                }
                box.put(line)
            }
            split.put(box)
            if (exact) split.put(label("Enter each selected person’s share in " + g.currency + ".",13,400,MUTED),top=9,left=10)
        }
        fun showMode() {
            mode.removeAllViews()
            mode.put(segments(modes,index) { index = it; showMode() })
            dialog.findViewById<TextView>(android.R.id.title)?.text = titleText()
            title.hint = if (index == 2) "Transfer" else "E.g. Drinks"
            payerTitle.text = listOf("Paid by","Received by","From")[index]
            payerView.text = payer + if (payer == g.me) " (Me)  ⌄" else "  ⌄"
            save.text = "✓  " + if (prior == null) "Save " + modes[index].lowercase() else "Save correction"
            showSplit()
            update()
        }
        fun showCurrency() {
            currencyView.text = (if (currency == "CAD") "$" else currency) + "  ⌄"
            currencyView.contentDescription = currency
            foreign.visibility = if (currency == g.currency) View.GONE else View.VISIBLE
            update()
        }
        body.put(mode,top=4)
        body.put(label("Title",17,600),top=30,left=20)
        body.put(row().apply {
            put(title,0,54,1f)
            put(label(badge?.let(::glyph) ?: "☻",22,center=true).apply {
                background = shape(FIELD,30)
                contentDescription = "Choose icon"
                tap {
                    pickIcon(glyphs.keys.toList()) {
                        badge = it.ifEmpty { null }
                        text = badge?.let(::glyph) ?: "☻"
                    }
                }
            },54,54,left=8)
            put(icon("Receipt",WHITE).apply {
                background = shape(FIELD,30)
                tap {
                    pickReceipt { file ->
                        if (!dialog.isShowing) file.delete()
                        else {
                            receipt?.delete()
                            receipt = file
                            background = shape(PRIMARY,30)
                            contentDescription = "Replace receipt"
                        }
                    }
                }
            },54,54,left=8)
        },top=8)
        body.put(label("Amount",17,600),top=26,left=20)
        body.put(row().apply {
            currencyView.background = shape(FIELD,30)
            currencyView.tap {
                choose("Currency",currencies) {
                    if (currency != currencies[it]) converted.text.clear()
                    currency = currencies[it]
                    showCurrency()
                }
            }
            put(currencyView,72,54)
            put(price,0,54,1f,left=8)
        },top=8)
        foreign.put(label("Amount in " + g.currency,17,600),top=18,left=20)
        foreign.put(converted,top=8)
        body.put(foreign)
        body.put(row().apply {
            put(payerTitle,0,weight=1.15f,left=20)
            put(label("When",17,600),0,weight=1f,left=20)
        },top=33)
        body.put(row().apply {
            put(payerView.apply {
                background = shape(FIELD,30)
                tap {
                    choose(payerTitle.text.toString(),g.people) {
                        payer = g.people[it]
                        if (recipient == payer) recipient = g.people.firstOrNull { it != payer }
                        showMode()
                    }
                }
            },0,54,1.2f)
            fun formatted() = DateFormat.getDateInstance(DateFormat.MEDIUM).format(date.time) + "  ⌄"
            put(label(formatted(),15,400,WHITE,true).apply {
                background = shape(FIELD,30)
                tap {
                    secure(DatePickerDialog(this@expenseForm,{ _,y,m,d ->
                        date.set(y,m,d)
                        text = formatted()
                    },date[Calendar.YEAR],date[Calendar.MONTH],date[Calendar.DAY_OF_MONTH]))
                }
            },0,54,1f,left=8)
        },top=8)
        body.put(split,top=24)
        footer(body,save)
        listOf(title,price,converted).plus(amounts.values).forEach { it.watch(::update) }
        save.tap {
            val entry = Entry(id=entryID,title=title.text.toString().trim().ifEmpty { "Transfer" },
                amount=total(),payer=payer,shares=shares(),recipient=recipient.takeIf { index == 2 },
                replaces=prior?.id,date=date.timeInMillis/1000.0,author=g.me,
                kind=modes[index].takeIf { index != 0 },icon=badge,
                originalCurrency=currency.takeIf { it != g.currency },
                originalAmount=price.amount().takeIf { currency != g.currency })
            val attached = receipt
            task({
                post(entry,g)
                attached == null || runCatching { saveReceipt(g,entry,attached) }.isSuccess
            }) { saved ->
                if (!saved) toast("Entry saved. Couldn’t save the receipt.")
                dialog.dismiss()
                render()
            }
        }
        dialog.setOnCancelListener { receipt?.delete() }
        showMode()
        showCurrency()
    }
}
