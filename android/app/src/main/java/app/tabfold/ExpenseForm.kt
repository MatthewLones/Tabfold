package app.tabfold

import android.app.DatePickerDialog
import android.graphics.Typeface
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
        val title = input("E.g. Drinks",prior?.title.orEmpty()).apply {
            contentDescription = "Title"
            background = null
            setPadding(0,0,0,0)
        }
        val price = moneyField(prior?.originalAmount ?: prior?.amount).apply {
            contentDescription = "Amount"
            background = null
            typeface = Typeface.create(Typeface.DEFAULT,600,false)
            setHintTextColor(MUTED)
            setPadding(0,0,0,0)
        }
        val converted = moneyField(prior?.takeIf { it.originalAmount != null }?.amount).apply {
            hint = "Equivalent in " + g.currency
            background = shape(CARD,14)
            minHeight = dp(48)
        }
        val amounts = g.people.associateWith { person ->
            moneyField(prior?.shares?.get(person)).apply {
                contentDescription = "Share for $person in " + g.currency
                gravity = Gravity.END or Gravity.CENTER_VERTICAL
                textSize = 16f
                background = shape(CARD,12)
                minHeight = dp(44)
                setPadding(dp(10),0,dp(10),0)
            }
        }
        val labels = g.people.associateWith { label("",16,600) }
        val save = button("",true) {}
        val mode = row().apply {
            background = shape(INK,17)
            setPadding(dp(4),dp(4),dp(4),dp(4))
        }
        val split = col()
        val remainder = label("",14,500,MUTED).apply { gravity = Gravity.END }
        val payerTitle = label("",13,500,MUTED)
        val payerView = label("",15,600)
        val currencyView = label("",15,600,WHITE,true)
        fun total() = if (currency == g.currency) price.amount() else converted.amount()
        fun shares(): Map<String,Long> = when {
            index == 2 -> emptyMap()
            exact -> members().associateWith { parseCents(amounts.getValue(it).text.toString()) ?: -1L }
            else -> Entry.divide(total(),members())
        }
        fun update() {
            price.textSize = when {
                price.length() > 8 -> 22f
                price.length() > 6 -> 30f
                else -> 42f
            }
            val parts = shares()
            if (!exact) labels.forEach { (p,view) -> view.text = parts[p]?.let(g::money) ?: "—" }
            if (index != 2 && included.isEmpty()) {
                remainder.text = "Select at least one person"
                remainder.setTextColor(RED)
            } else if (exact && index != 2) {
                val left = total() - parts.values.filter { it > 0 }.sum()
                val incomplete = left == 0L && parts.values.any { it < 0 }
                remainder.text = if (incomplete) "Enter each selected share"
                    else g.money(kotlin.math.abs(left)) + if (left < 0) " over" else " remaining"
                remainder.setTextColor(if (left < 0) RED else if (left == 0L && !incomplete) MINT else MUTED)
            }
            val valid = total() > 0 && price.amount() > 0 && title.text.trim().length <= 100 &&
                if (index == 2) recipient != null && payer != recipient
                else title.text.isNotBlank() && parts.values.all { it >= 0L } && parts.values.sum() == total()
            save.isEnabled = valid
            save.alpha = if (valid) 1f else .48f
        }
        fun display(p: String) = p + if (p == g.me) " (Me)" else ""
        fun detail(caption: TextView, value: TextView, action: () -> Unit) = col().apply {
            background = shape(FIELD,18)
            setPadding(dp(14),dp(10),dp(14),dp(10))
            minimumHeight = dp(68)
            gravity = Gravity.CENTER_VERTICAL
            put(caption)
            put(row().apply {
                put(value,0,weight=1f)
                put(label("⌄",14,600,BLUE,true),WRAP,left=4)
            },top=4)
            tap(action)
        }
        fun showSplit() {
            split.removeAllViews()
            if (index == 2) {
                split.put(detail(label("To",13,500,MUTED),label(display(recipient.orEmpty()),15,600)) {
                    val choices = g.people.filter { it != payer }
                    choose("To",choices.map(::display)) { recipient = choices[it]; showSplit(); update() }
                })
                return
            }
            split.put(row().apply {
                put(label("Split",18,600),WRAP)
                put(label("${included.size}/${g.people.size}",13,500,MUTED),0,weight=1f,left=8)
                put(label(if (exact) "Exact amounts  ⌄" else "Equally  ⌄",15,600,BLUE).apply {
                    minimumHeight = dp(44)
                    tap {
                        choose("Split",listOf("Equally","Exact amounts")) {
                            exact = it == 1
                            showSplit()
                            update()
                        }
                    }
                },WRAP)
            })
            if (exact || included.isEmpty()) split.put(remainder,top=4)
            val box = col().apply {
                background = shape(FIELD,18)
                setPadding(dp(14),0,dp(14),0)
            }
            g.people.sortedBy { it.lowercase() }.forEachIndexed { i,p ->
                if (i != 0) box.put(View(this).apply { setBackgroundColor(0x17ffffff) },h=1)
                val line = row().apply { minimumHeight = dp(54) }
                val on = p in included
                val check = label(if (on) "✓" else "",15,700,INK,true).apply {
                    background = shape(if (on) BLUE else CARD,7)
                    contentDescription = if (on) "Included" else "Excluded"
                }
                line.put(check,22,22)
                line.put(label(display(p),16,400,if (on) WHITE else MUTED),0,weight=1f,left=12)
                val value = if (exact && on) amounts.getValue(p) else labels.getValue(p)
                (value.parent as? ViewGroup)?.removeView(value)
                if (exact && on) {
                    line.put(value,106,left=10)
                } else {
                    if (exact) value.text = "—"
                    value.setTextColor(if (on) WHITE else MUTED)
                    line.put(value,WRAP,left=10)
                }
                line.tap {
                    if (!included.remove(p)) included.add(p)
                    showSplit()
                    update()
                }
                box.put(line)
            }
            split.put(box,top=if (exact) 8 else 4)
        }
        fun showMode() {
            mode.removeAllViews()
            modes.forEachIndexed { i, text ->
                mode.put(label(text,14,600,if (i == index) WHITE else MUTED,true).apply {
                    minimumHeight = dp(44)
                    isSelected = i == index
                    if (isSelected) background = shape(FIELD,13)
                    else tap { index = i; showMode() }
                },0,weight=1f,left=if (i == 0) 0 else 4)
            }
            dialog.findViewById<TextView>(android.R.id.title)?.text = titleText()
            title.hint = if (index == 2) "Transfer" else "E.g. Drinks"
            payerTitle.text = listOf("Paid by","Received by","From")[index]
            payerView.text = display(payer)
            save.text = "✓  " + if (prior == null) "Save " + modes[index].lowercase() else "Save correction"
            showSplit()
            update()
        }
        fun showCurrency() {
            currencyView.text = "$currency  ⌄"
            currencyView.contentDescription = "Currency, $currency"
            converted.visibility = if (currency == g.currency) View.GONE else View.VISIBLE
            update()
        }
        body.setPadding(0,dp(14),0,dp(16))
        body.put(mode)
        body.put(col().apply {
            background = shape(0xff1e283c.toInt(),21)
            setPadding(dp(18),dp(15),dp(18),dp(15))
            put(row().apply {
                put(label("Amount",14,600,BLUE),WRAP)
                put(label(g.name,14,400,MUTED).apply {
                    gravity = Gravity.END or Gravity.CENTER_VERTICAL
                    maxLines = 1
                    ellipsize = TextUtils.TruncateAt.END
                },0,weight=1f,left=10)
            })
            put(row().apply {
                put(price,0,weight=1f)
                put(currencyView.apply {
                    minimumHeight = dp(44)
                    background = shape(CARD,14)
                    tap {
                        choose("Currency",currencies) {
                            if (currency != currencies[it]) converted.text.clear()
                            currency = currencies[it]
                            showCurrency()
                        }
                    }
                },86,left=8)
            },top=6)
            put(converted,top=6)
        },top=12)
        body.put(row().apply {
            background = shape(FIELD,18)
            minimumHeight = dp(56)
            setPadding(dp(6),0,dp(6),0)
            put(label(badge?.let(::glyph) ?: "☺",23,color=BLUE,center=true).apply {
                contentDescription = "Choose icon"
                tap {
                    pickIcon(glyphs.keys.sorted()) {
                        badge = it.ifEmpty { null }
                        text = badge?.let(::glyph) ?: "☺"
                    }
                }
            },44,48)
            put(title,0,weight=1f,left=6)
            put(icon("Receipt",BLUE).apply {
                fun attach() {
                    pickReceipt { file ->
                        if (!dialog.isShowing) file.delete()
                        else {
                            receipt?.delete()
                            receipt = file
                            background = shape(0xff1b493f.toInt(),14)
                            contentDescription = "Replace receipt"
                        }
                    }
                }
                tap {
                    if (receipt == null) attach()
                    else choose("Receipt",listOf("Replace photo","Remove photo")) {
                        if (it == 0) attach()
                        else {
                            receipt?.delete()
                            receipt = null
                            background = null
                            contentDescription = "Receipt"
                        }
                    }
                }
            },44,48,left=6)
        },top=12)
        body.put(row().apply {
            put(detail(payerTitle,payerView) {
                choose(payerTitle.text.toString(),g.people.map(::display)) {
                    payer = g.people[it]
                    if (recipient == payer) recipient = g.people.firstOrNull { it != payer }
                    showMode()
                }
            },0,weight=1f)
            fun formatted() = DateFormat.getDateInstance(DateFormat.MEDIUM).format(date.time)
            val dateLabel = label(formatted(),15,600)
            put(detail(label("When",13,500,MUTED),dateLabel) {
                secure(DatePickerDialog(this@expenseForm,{ _,y,m,d ->
                    date.set(y,m,d)
                    dateLabel.text = formatted()
                },date[Calendar.YEAR],date[Calendar.MONTH],date[Calendar.DAY_OF_MONTH]).apply {
                    datePicker.minDate = 0
                    datePicker.maxDate = maxOf(System.currentTimeMillis(),date.timeInMillis)
                })
            },0,weight=1f,left=10)
        },top=12)
        body.put(split,top=12)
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
