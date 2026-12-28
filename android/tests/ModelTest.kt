package app.tabfold

import java.util.UUID
import org.json.JSONObject

private fun rejects(block: () -> Unit) {
    check(runCatching(block).exceptionOrNull() is IllegalArgumentException)
}

fun main() {
    check(parseCents("2,50") == 250L && parseCents(" 9.07 ") == 907L)
    check(parseCents("99999999.99") == 9_999_999_999L && parseCents("0") == 0L)
    listOf("-1", "1.111", "1e3", "9,00.00", "", "∞", "100000000").forEach { check(parseCents(it) == null) }

    val solo = Group(name = "Home", people = listOf("Ada"), me = "Ada",
        entries = listOf(Entry(title = "Soap", amount = 123, payer = "Ada", shares = mapOf("Ada" to 123L))))
    solo.validate()
    check(Group.from(solo.json()) == solo)
    check(solo.mine == 0L && solo.payments.isEmpty())
    val expanded = solo.copy(people = solo.people + "Ben")
    expanded.validate()
    check(expanded.entries == solo.entries && expanded.balances.getValue("Ben") == 0L)
    rejects { solo.copy(people = emptyList()).validate() }
    val demo = demoGroup()
    demo.validate()
    check(demo.currency == "CAD" && demo.symbol == "tram.fill" && demo.money(123456) == "$1,234.56")
    check(demo.paid - demo.share == demo.mine && demo.total == 48520L)
    check(Group.from(JSONObject(demo.json().toString())) == demo)

    val people = listOf("S", "M", "R")
    for (amount in 1L..1001L) {
        val shares = Entry.divide(amount, people).values
        check(shares.sum() == amount && shares.max() - shares.min() <= 1)
    }
    check(Entry.divide(2, people).values.toList() == listOf(1L, 1L, 0L))
    val bill = Entry(title = "Hotel", amount = 1001L, payer = "S", shares = Entry.divide(1001L, people))
    val first = Group(name = "Weekend", currency = "USD", people = people, me = "S", entries = listOf(bill))
    check(first.mine == 667L && first.balances.values.sum() == 0L)
    val correction = Entry(
        title = "  =SUM(\"A\",2)", amount = 1001, payer = "R", shares = mapOf("S" to 650L, "M" to 351L),
        replaces = bill.id, date = 10.0, author = "M", agent = true, recordedAt = 1_700_000_001.5
    )
    val edited = first.copy(entries = first.entries + correction)
    edited.validate()
    check(edited.mine == -650L && edited.expenses.size == 1)
    check(edited.payments.map { it.id } == listOf("1:SR", "1:MR"))

    val payments = edited.payments.map { it.copy(id = UUID.randomUUID().toString()) }
    val settled = edited.copy(entries = edited.entries + payments, server = "https://hidden.example")
    val saved = Group.from(JSONObject(settled.json().toString()).put("server", "https://wrong.example"))
    check(saved == settled.copy(server = null))
    check(saved.payments.isEmpty() && saved.balances.values.all { it == 0L })
    check(saved.records.map { it.sequence } == listOf(1, 2, 3, 4))
    check(saved.records.map { it.kind } == listOf("Expense", "Correction", "Reimbursement", "Reimbursement"))
    check(saved.records[0].replacedBySequence == 2 && saved.records[1].replacesSequence == 1)
    check(saved.balancesAfter(0).values.all { it == 0L })
    check(saved.balancesAfter(1)["S"] == 667L && saved.balancesAfter(2)["S"] == -650L)
    check(saved.balancesAfter(4) == saved.balances)
    val archive = JSONObject(settled.historyJSON())
    check(!archive.has("server") && !settled.json().has("server"))
    val events = archive.getJSONArray("records")
    check(List(events.length()) { Entry.from(events.getJSONObject(it).getJSONObject("entry")) } == saved.entries)
    val csv = settled.csv()
    val rows = csv.split("\r\n")
    check(rows.size == 6 && rows[1].contains(bill.id) && "hidden.example" !in csv)
    check(rows[2].contains("\"'  =SUM(\"\"A\"\",2)\"") && rows[2].endsWith("\"650\",\"351\",\"\""))
    check(rows[2].contains("1970-01-01T00:00:10Z") && rows[2].contains("2023-11-14T22:13:21Z"))

    val income = Entry(
        title = "Refund", amount = 102, payer = "A", shares = mapOf("A" to 51L, "B" to 51L),
        kind = "Income", icon = "gift.fill", originalCurrency = "USD", originalAmount = 75
    )
    val refund = Group(name = "Home", people = listOf("A", "B"), me = "A", entries = listOf(income))
    check(refund.mine == -51L && refund.total == -102L && refund.share == -51L)
    val transfer = Entry(title = "Transfer", amount = 51, payer = "A", shares = emptyMap(),
        recipient = "B", author = "B", kind = "Transfer")
    val paid = refund.copy(entries = refund.entries + transfer)
    paid.validate()
    check(paid.payments.isEmpty() && paid.total == -102L)
    check(paid.records.map { it.kind } == listOf("Income", "Transfer"))
    check(paid.csv().contains("\"USD\",\"75\""))
    check(Entry.from(transfer.json().put("originalAmount", JSONObject.NULL).put("icon", JSONObject.NULL)) == transfer)

    val revised = correction.copy(id = UUID.randomUUID().toString(), replaces = correction.id)
    val twice = edited.copy(entries = edited.entries + revised)
    twice.validate()
    check(twice.active == listOf(revised) && twice.records[1].replacedBySequence == 3)
    rejects { twice.copy(entries = twice.entries + revised.copy(id = UUID.randomUUID().toString())).validate() }
    rejects { paid.copy(entries = paid.entries + income.copy(id = UUID.randomUUID().toString(), replaces = transfer.id)).validate() }
    rejects { refund.copy(people = listOf("A", "a")).validate() }
    rejects { refund.copy(entries = listOf(income, income)).validate() }
    rejects { Entry.from(income.json().put("amount", 102.2)) }
    rejects { Entry.from(income.json().put("amount", "102")) }
    listOf(
        income.copy(originalAmount = null), income.copy(originalCurrency = "XYZ"),
        income.copy(amount = 103), income.copy(shares = mapOf("A" to -1L, "B" to 103L)),
        income.copy(date = Double.NaN), income.copy(payer = "M"), income.copy(kind = "Transfer"),
        transfer.copy(shares = mapOf("A" to 51L)), transfer.copy(recipient = "A"),
        transfer.copy(kind = "Income"), transfer.copy(replaces = income.id)
    ).forEach { invalid -> rejects { refund.copy(entries = listOf(invalid)).validate() } }
    println("Android ledger tests passed: splits, corrections, replay, settlements, income, transfers, validation, CSV and JSON.")
}

private fun demoGroup(): Group {
    val names = listOf("Sam", "Alex", "Mia", "Theo")
    val now = System.currentTimeMillis() / 1000.0
    val entries = listOf(
        Triple("Apartment", 24000L, 0), Triple("Airport taxi", 3800L, 2),
        Triple("Groceries", 6640L, 1), Triple("Dinner by the river", 11200L, 3),
        Triple("Coffee & pastries", 2880L, 0)
    ).mapIndexed { index, (title, amount, payer) ->
        Entry(title = title, amount = amount, payer = names[payer],
            shares = Entry.divide(amount, names), date = now - (4 - index) * 82000)
    }
    return Group(name = "Lisbon", people = names, me = names.first(), entries = entries, sample = true)
}
