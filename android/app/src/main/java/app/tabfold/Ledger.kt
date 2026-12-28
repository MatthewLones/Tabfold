package app.tabfold

import java.math.BigDecimal
import java.text.NumberFormat
import java.time.Instant
import java.util.Locale
import java.util.UUID
import org.json.JSONArray
import org.json.JSONObject

private val locales = mapOf(
    "AUD" to "en-AU", "CAD" to "en-CA", "EUR" to "en-IE", "GBP" to "en-GB",
    "INR" to "en-IN", "NZD" to "en-NZ", "USD" to "en-US"
)
val currencies = locales.keys.sorted()
private val validAmount = 1L..9_999_999_999L
private val validTime = 0.0..253_402_300_799.0
private val decimalInput = Regex("[0-9]{1,8}(\\.[0-9]{1,2})?")
private val uuid = Regex("(?i)[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}")

fun parseCents(input: String): Long? {
    val value = input.trim().replace(',', '.')
    if (!decimalInput.matches(value)) return null
    return BigDecimal(value).movePointRight(2).longValueExact()
}

// Android's getLong/getString can silently coerce fractional amounts and nulls.
private fun JSONObject.string(key: String) = requireNotNull(get(key) as? String)
private fun JSONObject.optional(key: String) = if (isNull(key)) null else string(key)
private fun JSONObject.flag(key: String) = if (has(key)) requireNotNull(get(key) as? Boolean) else false
private fun JSONObject.seconds(key: String) = requireNotNull(get(key) as? Number).toDouble()
private fun JSONObject.cents(key: String): Long {
    val n = get(key)
    require(n is Int || n is Long) { "Expected whole cents." }
    return (n as Number).toLong()
}

data class Entry(
    val id: String = UUID.randomUUID().toString(),
    val title: String,
    val amount: Long,
    val payer: String,
    val shares: Map<String, Long>,
    val recipient: String? = null,
    val replaces: String? = null,
    val date: Double = System.currentTimeMillis() / 1000.0,
    val author: String = payer,
    val agent: Boolean = false,
    val recordedAt: Double? = null,
    val kind: String? = null,
    val icon: String? = null,
    val originalCurrency: String? = null,
    val originalAmount: Long? = null
) {
    val sign: Int get() = if (kind == "Income") -1 else 1
    val typeName: String get() = kind ?: if (recipient == null) "Expense" else "Reimbursement"

    fun json(): JSONObject = JSONObject()
        .put("id", id).put("title", title).put("amount", amount).put("payer", payer)
        .put("shares", JSONObject(shares)).put("date", date).put("author", author)
        .put("agent", agent).put("recipient", recipient).put("replaces", replaces)
        .put("recordedAt", recordedAt).put("kind", kind).put("icon", icon)
        .put("originalCurrency", originalCurrency).put("originalAmount", originalAmount)

    companion object {
        // Like iOS, allocate leftover cents in member order.
        fun divide(amount: Long, people: List<String>): Map<String, Long> {
            if (people.isEmpty()) return emptyMap()
            val base = amount / people.size
            val extra = amount % people.size
            return people.mapIndexed { index, person ->
                person to if (index < extra) base + 1 else base
            }.toMap()
        }

        fun from(obj: JSONObject): Entry = with(obj) {
            val parts = getJSONObject("shares")
            Entry(
                id = string("id"), title = string("title"), amount = cents("amount"),
                payer = string("payer"), shares = parts.keys().asSequence().associateWith { parts.cents(it) },
                recipient = optional("recipient"), replaces = optional("replaces"),
                date = seconds("date"), author = string("author"), agent = flag("agent"),
                recordedAt = if (isNull("recordedAt")) null else seconds("recordedAt"),
                kind = optional("kind"), icon = optional("icon"), originalCurrency = optional("originalCurrency"),
                originalAmount = if (isNull("originalAmount")) null else cents("originalAmount")
            )
        }
    }
}

data class LedgerRecord(
    val sequence: Int,
    val entry: Entry,
    val kind: String,
    val replacesSequence: Int?,
    val replacedBySequence: Int?
) {
    val id: String get() = entry.id
    fun json(): JSONObject = JSONObject()
        .put("sequence", sequence).put("entry", entry.json()).put("kind", kind)
        .put("replacesSequence", replacesSequence).put("replacedBySequence", replacedBySequence)
}

data class Group(
    val id: String = UUID.randomUUID().toString(),
    val name: String,
    val currency: String = defaultCurrency,
    val people: List<String>,
    val me: String,
    val entries: List<Entry> = emptyList(),
    val server: String? = null,
    val archived: Boolean = false,
    val sample: Boolean = false,
    val icon: String? = null
) {
    val symbol: String get() = icon?.takeIf { it in icons } ?: if (sample) "tram.fill" else "house.fill"
    val active: List<Entry> by lazy {
        val replaced = entries.mapNotNullTo(hashSetOf()) { it.replaces }
        entries.filterNot { it.id in replaced }
    }
    val expenses: List<Entry> by lazy { active.filter { it.recipient == null } }
    val total: Long get() = expenses.sumOf { it.sign * it.amount }
    val paid: Long get() = expenses.sumOf { if (it.payer == me) it.sign * it.amount else 0L }
    val share: Long get() = expenses.sumOf { it.sign * (it.shares[me] ?: 0L) }
    val mine: Long get() = balances[me] ?: 0L
    val balanceLabel: String get() = when {
        mine == 0L -> "Settled up"
        mine > 0L -> "You’re owed"
        else -> "You owe"
    }

    fun label(person: String) = if (person == me) "You" else person

    private val formatter by lazy {
        NumberFormat.getCurrencyInstance(Locale.forLanguageTag(locales.getValue(currency)))
    }

    fun money(amount: Long): String = synchronized(formatter) {
        formatter.format(BigDecimal.valueOf(amount, 2))
    }

    val balances: Map<String, Long> by lazy {
        val net = people.associateWith { 0L }.toMutableMap()
        for (e in active) {
            net[e.payer] = net.getValue(e.payer) + e.sign * e.amount
            for ((person, cost) in e.shares) net[person] = net.getValue(person) - e.sign * cost
            e.recipient?.let { net[it] = net.getValue(it) - e.amount }
        }
        net
    }

    fun balancesAfter(sequence: Int): Map<String, Long> = copy(entries = entries.take(sequence)).balances

    // Stable UI identifiers for suggestions only. Recording one creates a new UUID.
    val payments: List<Entry> by lazy {
        val net = balances.toMutableMap()
        val result = mutableListOf<Entry>()
        for (from in people) {
            for (to in people) {
                val amount = minOf(-net.getValue(from), net.getValue(to))
                if (amount <= 0) continue
                result += Entry(
                    id = "${from.toByteArray().size}:$from$to", title = "Settlement", amount = amount,
                    payer = from, shares = emptyMap(), recipient = to, author = me
                )
                net[from] = net.getValue(from) + amount
                net[to] = net.getValue(to) - amount
            }
        }
        result
    }

    // Preserve append order even when a bill is backdated or corrected multiple times.
    val records: List<LedgerRecord> by lazy {
        val positions = mutableMapOf<String, Int>()
        val replacements = mutableMapOf<String, Int>()
        entries.forEachIndexed { i, e ->
            positions[e.id] = i + 1
            e.replaces?.let { replacements[it] = i + 1 }
        }
        entries.mapIndexed { i, e ->
            LedgerRecord(
                i + 1, e, if (e.replaces == null) e.typeName else "Correction",
                e.replaces?.let { positions[it] }, replacements[e.id]
            )
        }
    }

    fun validate() {
        require(uuid.matches(id) && currency in currencies) { "Invalid group ID or currency." }
        require(name.isNotBlank() && name.codePointCount(0, name.length) <= 60) { "Check the group name." }
        require(icon == null || icon.codePointCount(0, icon.length) <= 40)
        val members = people.toSet()
        require(people.size in 2..50 && me in members &&
            people.map { it.lowercase() }.toSet().size == people.size &&
            people.all { it.trim() == it && it.codePointCount(0, it.length) in 1..40 }
        ) { "Use 2–50 distinct names, each up to 40 characters." }
        require(entries.size <= 100_000) { "Too many entries." }
        val ids = hashSetOf<String>()
        val bills = hashSetOf<String>()
        for (e in entries) {
            require(uuid.matches(e.id) && ids.add(e.id)) { "Invalid or repeated entry ID." }
            require(e.title.isNotBlank() && e.title.codePointCount(0, e.title.length) <= 100) { "Check the title." }
            require(e.icon == null || e.icon.codePointCount(0, e.icon.length) <= 50)
            require(e.payer in members && e.author in members) { "Unknown group member." }
            require(e.amount in validAmount && e.date in validTime && (e.recordedAt ?: 0.0) in validTime)
            require((e.originalCurrency == null) == (e.originalAmount == null) &&
                (e.originalAmount ?: 1L) in validAmount && (e.originalCurrency ?: currency) in currencies
            ) { "Check the original amount and currency." }
            if (e.recipient != null) {
                require((e.kind == null || e.kind == "Transfer") && e.recipient in members &&
                    e.recipient != e.payer && e.shares.isEmpty() && e.replaces == null
                ) { "Invalid transfer." }
            } else {
                require(e.kind == null || e.kind == "Expense" || e.kind == "Income")
                require(e.shares.all { (person, amount) -> person in members && amount in 0L..e.amount } &&
                    e.shares.values.sum() == e.amount
                ) { "Shares must equal the total." }
                require(e.replaces == null || bills.remove(e.replaces)) { "This entry has changed." }
                bills.add(e.id)
            }
        }
    }

    // Connection info is private to the device. Never accept or export a server address here.
    fun json(): JSONObject = JSONObject()
        .put("id", id).put("name", name).put("currency", currency).put("people", JSONArray(people))
        .put("me", me).put("archived", archived).put("sample", sample).put("icon", icon)
        .put("entries", JSONArray().apply { entries.forEach { put(it.json()) } })

    fun historyJSON(): String = JSONObject()
        .put("version", 1).put("groupID", id).put("name", name).put("currency", currency)
        .put("people", JSONArray(people)).put("amountUnit", "cents").put("dateUnit", "Unix seconds")
        .put("records", JSONArray().apply { records.forEach { put(it.json()) } }).toString(2)

    fun csv(): String = buildString {
        fun quote(value: String): String {
            val unsafe = value.trimStart().firstOrNull()?.let { it in "=+-@" } == true ||
                value.firstOrNull()?.let { it in "\t\r\n" } == true
            return "\"" + (if (unsafe) "'" else "") + value.replace("\"", "\"\"") + "\""
        }
        fun row(fields: List<Any?>) {
            fields.joinTo(this, separator = ",", postfix = "\r\n") { quote(it?.toString().orEmpty()) }
        }
        row(listOf(
            "sequence", "type", "expense_date_utc", "recorded_at_utc", "title", "currency",
            "amount_cents", "payer", "recipient", "recorded_by", "agent", "replaces_sequence",
            "replaced_by_sequence", "entry_id", "replaces_id", "group_id", "group_name", "entry_type",
            "original_currency", "original_amount_cents", "icon"
        ) + people.map { "share_cents: $it" })
        for (record in records) {
            val e = record.entry
            row(listOf(
                record.sequence, record.kind, Instant.ofEpochSecond(e.date.toLong()),
                e.recordedAt?.let { Instant.ofEpochSecond(it.toLong()) }, e.title, currency, e.amount,
                e.payer, e.recipient, e.author, e.agent, record.replacesSequence, record.replacedBySequence,
                e.id, e.replaces, id, name, e.typeName, e.originalCurrency, e.originalAmount, e.icon
            ) + people.map { e.shares[it] })
        }
    }

    companion object {
        const val defaultCurrency = "CAD"
        val icons = listOf(
            "house.fill", "beach.umbrella.fill", "tram.fill", "wineglass.fill", "airplane", "tent.fill",
            "snowflake", "cart.fill", "mountain.2.fill", "birthday.cake.fill", "sun.max.fill", "flame.fill",
            "gift.fill", "car.fill", "fork.knife", "soccerball", "guitars.fill", "sailboat.fill",
            "leaf.fill", "map.fill", "water.waves", "bicycle", "backpack.fill", "heart.fill", "star.fill"
        )

        fun from(obj: JSONObject): Group = with(obj) {
            val names = getJSONArray("people")
            val ledger = if (has("entries")) getJSONArray("entries") else JSONArray()
            require(names.length() in 2..50 && ledger.length() <= 100_000)
            Group(
                id = string("id"), name = string("name"), currency = string("currency"),
                people = List(names.length()) { requireNotNull(names.get(it) as? String) },
                me = string("me"), entries = List(ledger.length()) { Entry.from(ledger.getJSONObject(it)) },
                archived = flag("archived"), sample = flag("sample"), icon = optional("icon")
            ).also { it.validate() }
        }

        fun demo(): Group {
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
    }
}
