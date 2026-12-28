package app.tabfold

import android.content.Context
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.AtomicFile
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.io.FileNotFoundException
import java.io.IOException
import java.security.KeyStore
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

/** Run load and all ledger operations on one serial worker. Views read committed snapshots. */
class Store(context: Context) {
    private val preferences = context.getSharedPreferences("navigation", Context.MODE_PRIVATE)
    private val file = AtomicFile(File(context.noBackupFilesDir, "ledger.bin"))
    private var loaded = false
    private var links = emptyMap<String, Connection>()

    @Volatile
    var groups: List<Group> = emptyList()
        private set

    var selected: String
        get() = preferences.getString("selected", "").orEmpty()
        set(value) { preferences.edit().putString("selected", value).apply() }

    val current: Group?
        get() {
            val id = selected
            val snapshot = groups
            return snapshot.find { it.id == id } ?: snapshot.find { !it.archived } ?: snapshot.firstOrNull()
        }

    /** True only when the ledger file does not yet exist. */
    fun load(): Boolean {
        if (loaded) return false
        try {
            val bytes = try {
                file.openRead().use { it.readBytes() }
            } catch (error: FileNotFoundException) {
                if (file.baseFile.exists() || File(file.baseFile.path + ".bak").exists()) throw error
                loaded = true
                return true
            }
            val cipher = Cipher.getInstance("AES/GCM/NoPadding")
            cipher.init(Cipher.DECRYPT_MODE, deviceKey(create = false), GCMParameterSpec(128, bytes, 0, 12))
            val data = JSONObject(String(cipher.doFinal(bytes, 12, bytes.size - 12), Charsets.UTF_8))
            check(data.getInt("version") == 1)
            val rows = data.getJSONArray("groups")
            val credentials = mutableMapOf<String, Connection>()
            val ids = mutableSetOf<String>()
            val restored = List(rows.length()) { index ->
                val row = rows.getJSONObject(index)
                val group = Group.from(row.getJSONObject("group"))
                check(ids.add(group.id))
                if (row.has("connection")) {
                    val link = Connection(row.getString("connection"))
                    credentials[group.id] = link
                    group.copy(server = link.address)
                } else group
            }
            links = credentials
            groups = restored
            loaded = true
            return false
        } catch (_: Exception) {
            throw IOException("Couldn’t open your ledger. The original file has been left untouched.")
        }
    }

    // Keep credentials and their corresponding histories in the same atomic, encrypted file.
    // The setup code and newly issued invitation/agent codes are never saved.
    private fun deviceKey(create: Boolean): SecretKey {
        val alias = "app.tabfold.ledger.v1"
        val provider = "AndroidKeyStore"
        val keys = KeyStore.getInstance(provider).apply { load(null) }
        (keys.getKey(alias, null) as? SecretKey)?.let { return it }
        check(create)
        val spec = KeyGenParameterSpec.Builder(alias, KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT)
            .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
            .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
            .setKeySize(256)
            .build()
        return KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, provider)
            .apply { init(spec) }.generateKey()
    }

    private fun persist(next: List<Group>, credentials: Map<String, Connection> = links) {
        check(loaded) { "Ledger unavailable. Reopen the app." }
        try {
            val rows = JSONArray()
            for (group in next) {
                val link = credentials[group.id]
                check(group.server == link?.address)
                val row = JSONObject().put("group", group.json())
                if (link != null) row.put("connection", "${link.address}#${link.token}")
                rows.put(row)
            }
            val data = JSONObject().put("version", 1).put("groups", rows)
            val cipher = Cipher.getInstance("AES/GCM/NoPadding")
            cipher.init(Cipher.ENCRYPT_MODE, deviceKey(create = true))
            val iv = cipher.iv
            check(iv.size == 12)
            val encrypted = cipher.doFinal(data.toString().toByteArray())
            val output = file.startWrite()
            try {
                output.write(iv)
                output.write(encrypted)
                file.finishWrite(output)
            } catch (error: Exception) {
                file.failWrite(output)
                throw error
            }
        } catch (_: Exception) {
            throw IOException("Couldn’t save the ledger on this phone. Check available storage and try again.")
        }
        links = credentials
        groups = next
    }

    private fun latest(group: Group) = groups.find { it.id == group.id }
        ?: throw IllegalArgumentException("Reopen the group and try again.")

    private fun link(group: Group) = links[group.id]
        ?: throw IllegalArgumentException("Ask the host for a new invitation.")

    private fun save(group: Group, connection: Connection? = null): Group {
        val index = groups.indexOfFirst { it.id == group.id }
        val next = groups.toMutableList()
        if (index < 0) next.add(group) else next[index] = group
        persist(next, if (connection == null) links else links + (group.id to connection))
        return group
    }

    /** Local metadata edits, new groups and per-device archiving. Events go through post. */
    fun update(group: Group) {
        group.validate()
        val old = groups.find { it.id == group.id }
        if (old == null) {
            require(group.server == null) { "Join this group with an invitation." }
        } else {
            val allowed = if (old.server != null) old else old.copy(
                name = group.name, icon = group.icon, people = group.people
            )
            require(group == allowed.copy(archived = group.archived) && group.people.take(old.people.size) == old.people) {
                "Saved history has changed. Reopen this group before continuing."
            }
        }
        save(group)
    }

    fun remove(group: Group) {
        val old = latest(group)
        require(old.sample && old.server == null) { "Only a local sample can be removed." }
        persist(groups.filterNot { it.id == old.id })
        if (selected == old.id) selected = ""
    }

    private fun checked(old: Group, fresh: Group): Group {
        require(old.id == fresh.id && old.me == fresh.me && old.currency == fresh.currency &&
            fresh.people.take(old.people.size) == old.people) { "Unexpected group or account." }
        require(fresh.entries.size >= old.entries.size &&
            fresh.entries.subList(0, old.entries.size) == old.entries) {
            "The host returned conflicting history. Your saved ledger is unchanged."
        }
        return fresh.copy(server = old.server, archived = old.archived)
    }

    fun join(code: String): Group {
        val connection = Connection(code)
        val fresh = connection.read()
        val prior = groups.find { it.id == fresh.id }
        if (prior != null) {
            require(prior.server == connection.address) { "This group already has a different host." }
            checked(prior, fresh)
        }
        val joined = save(fresh.copy(server = connection.address), connection)
        selected = joined.id
        return joined
    }

    fun share(group: Group, code: String): Group {
        val old = latest(group)
        require(!old.archived && old.server == null && old.me == old.people.first()) {
            "Only the owner can share an active local group."
        }
        // POST /groups stores this exact snapshot. Commit the owner's new credential
        // immediately so a failed follow-up read can't lose access to the group.
        val connection = Connection(code).create(old)
        return save(old.copy(server = connection.address), connection)
    }

    fun refresh(group: Group): Group {
        val old = latest(group)
        if (old.server == null) return old
        val fresh = checked(old, link(old).read())
        return if (fresh == old) old else save(fresh)
    }

    fun addPerson(group: Group, person: String): Group {
        val old = latest(group)
        require(!old.archived && old.me == old.people.first()) { "Only the owner can add people." }
        require(old.people.size < 50) { "A group can include up to 50 people." }
        require(person.isNotBlank() && person == person.trim() && person.codePointCount(0, person.length) <= 40) {
            "Enter a name of up to 40 characters."
        }
        require(old.people.none { it.equals(person, ignoreCase = true) }) { "That name is already in the group." }
        val fresh = checked(old, link(old).addPerson(person))
        require(person in fresh.people) { "The server didn’t confirm the new member. Refresh this group." }
        return save(fresh)
    }

    fun post(entry: Entry, group: Group): Group {
        val old = latest(group)
        require(!old.archived) { "Restore this group before adding an entry." }
        val event = entry.copy(author = old.me, agent = false)
        old.entries.find { it.id == event.id }?.let {
            require(it == event.copy(recordedAt = it.recordedAt)) { "Request ID already used." }
            return old
        }
        if (event.recipient != null && event.kind != "Transfer") {
            val balances = old.balances
            require(event.amount <= minOf(-balances.getValue(event.payer), balances.getValue(event.recipient))) {
                "Balances have changed. Check the group first."
            }
        }
        val recorded = event.copy(recordedAt = System.currentTimeMillis() / 1000.0)
        val next = old.copy(entries = old.entries + recorded)
        next.validate()
        if (old.server == null) return save(next)
        val fresh = checked(old, link(old).append(event))
        val echo = fresh.entries.find { it.id == event.id }
        require(echo != null && echo == event.copy(recordedAt = echo.recordedAt)) {
            "The server did not confirm the entry. Refresh this group."
        }
        return save(fresh)
    }

    fun issue(group: Group, person: String, agent: Boolean, revoke: Boolean = false): String {
        val connection = link(latest(group))
        val token = connection.grant(person, agent, revoke)
        return if (revoke) "" else "${connection.address}#$token"
    }
}
