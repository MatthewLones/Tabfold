package app.tabfold

import java.io.File
import java.io.IOException
import java.util.UUID

fun main(args: Array<String>) {
    val link = Connection(readln())
    when (args.single()) {
        "create" -> {
            val group = Group(
                name = "Camp ☀️", currency = "CAD", people = listOf("Ada"),
                me = "Ada", icon = "tent.fill"
            )
            val owner = link.create(group)
            check(owner.read().people == listOf("Ada"))
            check(owner.addPerson("Ben").people == listOf("Ada", "Ben"))
            check(owner.addPerson("Ben").people == listOf("Ada", "Ben"))
            val invite = owner.grant("Ben", agent = false)
            val member = Connection(link.address + "#" + invite)
            check(runCatching { member.addPerson("Other") }.exceptionOrNull() is IOException)
            val updated = owner.addPerson("Céline")
            check(updated.people == listOf("Ada", "Ben", "Céline"))
            check(member.read().people == updated.people)
            // Private pipe to the harness, never a command line argument.
            println(owner.token)
            println(invite)
        }
        "correct" -> {
            val group = link.read()
            check(group.me == "Ada" && group.currency == "CAD")
            val expense = group.entries.single()
            check(expense.author == "Ben" && expense.agent && expense.recordedAt != null)
            check(expense.title == "Café, \"breakfast\"" && expense.icon == "☕️")
            check(expense.originalCurrency == "EUR" && expense.originalAmount == 675L)
            check(expense.shares == mapOf("Ada" to 334L, "Ben" to 334L, "Céline" to 333L))
            val correction = expense.copy(
                id = UUID.randomUUID().toString(), replaces = expense.id, amount = 1003,
                shares = Entry.divide(1003, group.people), author = group.me,
                originalAmount = 676, recordedAt = null, agent = false
            )
            val updated = link.append(correction)
            check(updated.active.single().id == correction.id)
            check(updated.balances == mapOf("Ada" to -335L, "Ben" to 669L, "Céline" to -334L))
            check(link.append(correction).entries == updated.entries)
            // The original expense is no longer active, so a stale edit must fail.
            val stale = correction.copy(id = UUID.randomUUID().toString())
            check(runCatching { link.append(stale) }.exceptionOrNull() is IOException)
        }
        "repay" -> {
            val group = link.read()
            check(group.entries.size == 3 && group.entries.last().kind == "Income")
            check(group.total == 902L && group.mine == -402L)
            check(group.balancesAfter(1) == mapOf("Ada" to -334L, "Ben" to 667L, "Céline" to -333L))
            val payment = group.payments.first()
            check(payment.payer == "Ada" && payment.recipient == "Ben" && payment.amount == 402L)
            val updated = link.append(payment.copy(id = UUID.randomUUID().toString()))
            check(updated.mine == 0L && updated.payments.single().amount == 301L)
        }
        "export" -> {
            val group = link.read().copy(server = link.address)
            check(group.entries.size == 5 && group.balances.values.all { it == 0L })
            check(group.payments.isEmpty() && !group.json().has("server"))
            File("android.json").writeText(group.historyJSON())
            File("android.csv").writeText(group.csv())
        }
        else -> error("Unknown test phase")
    }
}
