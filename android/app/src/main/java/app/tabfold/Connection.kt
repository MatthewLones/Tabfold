package app.tabfold

import org.json.JSONException
import org.json.JSONObject
import java.io.IOException
import java.net.HttpURLConnection
import java.net.URI

/** The part after '#' is a bearer credential. Never include it in a URL or an error. */
class Connection(code: String) {
    val address: String
    val token: String

    init {
        val invalid = "Use the entire connection code from the host, including the server address."
        val parts = code.trim().split('#')
        require(parts.size == 2 && parts[1].isNotEmpty() && parts[1].all { it in '!'..'~' }) { invalid }
        address = parts[0].trimEnd('/')
        token = parts[1]
        val uri = runCatching { URI(address) }.getOrNull()
        require(uri != null && uri.host != null && uri.rawUserInfo == null && uri.rawQuery == null &&
            uri.port <= 65535 && (uri.scheme == "https" ||
            (uri.scheme == "http" && uri.host in listOf("localhost", "127.0.0.1", "10.0.2.2")))) { invalid }
    }

    fun read(): Group = Group.from(request("group"))

    fun create(group: Group): Connection {
        group.validate()
        val key = issuedKey(request("groups", group.json()))
        return Connection("$address#$key")
    }

    fun addPerson(person: String): Group =
        Group.from(request("members", JSONObject().put("person", person)))

    fun append(entry: Entry): Group = Group.from(request("entries", entry.json()))

    fun grant(person: String, agent: Boolean, revoke: Boolean = false): String {
        val body = JSONObject().put("person", person).put("agent", agent).put("revoke", revoke)
        return issuedKey(request("keys", body), revoke)
    }

    private fun issuedKey(response: JSONObject, revoke: Boolean = false): String {
        val key = response.opt("token")
        require(key is String && (if (revoke) key.isEmpty() else key.matches(Regex("[A-Za-z0-9_-]+")))) {
            "The server returned an invalid key."
        }
        return key
    }

    private fun request(path: String, body: JSONObject? = null): JSONObject {
        val http = URI("$address/$path").toURL().openConnection() as HttpURLConnection
        try {
            http.connectTimeout = 12_000
            http.readTimeout = 12_000
            http.instanceFollowRedirects = false
            http.useCaches = false
            http.setRequestProperty("Authorization", "Bearer $token")
            http.setRequestProperty("Content-Type", "application/json")
            if (body != null) {
                val bytes = body.toString().toByteArray()
                http.requestMethod = "POST"
                http.doOutput = true
                http.setFixedLengthStreamingMode(bytes.size)
                http.outputStream.use { it.write(bytes) }
            }
            val status = http.responseCode
            if (status !in 200..299) {
                val message = when (status) {
                    401 -> if (path == "groups") "Invalid host setup code." else "Invalid or revoked key."
                    403 -> "Permission denied."
                    409 -> when (path) {
                        "groups" -> "Already shared on this host."
                        "members" -> "Check the name and refresh the group."
                        else -> "The ledger has changed. Refresh and check the entry."
                    }
                    400, 422 -> "Check the group and entry details."
                    else -> "The server could not complete the request (HTTP $status)."
                }
                throw IOException(message)
            }
            return JSONObject(http.inputStream.bufferedReader().use { it.readText() })
        } catch (_: JSONException) {
            throw IOException("The server returned an invalid response.")
        } finally {
            http.disconnect()
        }
    }
}
