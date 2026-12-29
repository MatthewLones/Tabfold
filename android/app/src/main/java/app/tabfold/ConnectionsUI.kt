package app.tabfold

import android.app.AlertDialog
import android.content.ActivityNotFoundException
import android.content.Intent
import android.net.Uri
import android.text.InputType
import android.view.Gravity
import android.view.View
import android.view.inputmethod.EditorInfo
import android.widget.LinearLayout

fun MainActivity.profile(body: LinearLayout) {
    body.put(label("Profile", 34, 700))
    current?.let { group ->
        val person = row().apply {
            background = shape(CARD)
            gravity = Gravity.CENTER_VERTICAL
            setPadding(dp(16), dp(14), dp(16), dp(14))
        }
        person.put(icon("Profile", MUTED).apply {
            contentDescription = null
            scaleX = 2.15f
            scaleY = 2.15f
        }, 46, 46)
        val name = col()
        name.put(label(group.me, 19, 600))
        name.put(label(group.name, 13, 400, MUTED), top = 4)
        person.put(name, 0, weight = 1f, left = 12)
        body.put(person, top = 15)
    }
    body.put(button("Join a group") { joinGroup() }, top = 15)
    val active = books.filterNot { it.archived }
    if (active.isNotEmpty()) body.put(label("Agent connections", 17, 600), top = 25)
    for (group in active) {
        val card = row().apply {
            background = shape(CARD)
            gravity = Gravity.CENTER_VERTICAL
            setPadding(dp(16), dp(14), dp(16), dp(14))
            tap { if (group.server == null) shareGroup(group) else agents(group) }
        }
        card.put(label(glyph(group.symbol), 35, 400, WHITE, true), 46)
        val text = col()
        text.put(label(group.name, 16, 600))
        text.put(label(if (group.server == null) "Set up sharing" else "Manage access", 13, 400, MUTED), top = 4)
        card.put(text, 0, weight = 1f, left = 14)
        card.put(label("›", 25, 600, MUTED), WRAP, left = 10)
        body.put(card, top = 15)
    }
    body.put(label("Privacy policy", 16, 500, BLUE, true).apply {
        tap {
            val policy = Uri.parse("https://github.com/MatthewLones/Tabfold/blob/main/PRIVACY.md")
            try {
                startActivity(Intent(Intent.ACTION_VIEW, policy))
            } catch (_: ActivityNotFoundException) {
                toast("See PRIVACY.md at github.com/MatthewLones/Tabfold.")
            }
        }
    }, h = 48, top = 15)
}

private fun MainActivity.codeField(hint: String) = input(hint).apply {
    inputType = InputType.TYPE_CLASS_TEXT or InputType.TYPE_TEXT_VARIATION_PASSWORD
    setSingleLine(true)
    isSaveEnabled = false
    importantForAutofill = View.IMPORTANT_FOR_AUTOFILL_NO
    imeOptions = EditorInfo.IME_ACTION_DONE or EditorInfo.IME_FLAG_NO_PERSONALIZED_LEARNING
}

fun MainActivity.joinGroup() {
    sheet("Join a group") { body, dialog ->
        body.put(label("Paste your personal invitation from someone you trust. Only use the code for your name.",
            15, 400, MUTED), top = 15)
        val field = codeField("Invitation code")
        body.put(field, top = 15)
        body.put(button("Join", true) {
            val code = field.text.toString()
            task({ join(code) }) { group ->
                field.text.clear()
                dialog.dismiss()
                open(group)
            }
        }, top = 15)
    }
}

fun MainActivity.shareGroup(g: Group) {
    sheet("Share group") { body, dialog ->
        body.put(label(g.name, 18, 600), top = 15)
        body.put(label("Set up sharing", 16, 600), top = 15)
        body.put(label("Enter a code from a trusted edensplit host. Group names and bill history will sync to that host. Photos stay on your phone.",
            15, 400, MUTED), top = 6)
        val field = codeField("Host setup code")
        body.put(field, top = 15)
        body.put(button("Share this group", true) {
            val code = field.text.toString()
            task({ share(g, code) }) {
                field.text.clear()
                dialog.dismiss()
                render()
            }
        }, top = 15)
        body.put(label("Server setup guide", 16, 500, BLUE, true).apply {
            tap {
                val guide = Uri.parse("https://github.com/MatthewLones/Tabfold#sharing")
                try {
                    startActivity(Intent(Intent.ACTION_VIEW, guide))
                } catch (_: ActivityNotFoundException) {
                    toast("Open the edensplit setup guide on GitHub.")
                }
            }
        }, h = 48, top = 8)
    }
}

fun MainActivity.invitations(g: Group) {
    sheet("Invitations") { body, dialog ->
        body.put(label(g.name, 18, 600), top = 15)
        val owner = g.me == g.people.first()
        if (owner && !g.archived && g.people.size < 50) {
            val field = input("Name")
            body.put(field, top = 16)
            body.put(button("Add person", true) {
                val name = field.text.toString().trim()
                task({ addPerson(g, name) }) { updated ->
                    render(keep = true)
                    if (dialog.isShowing) {
                        dialog.dismiss()
                        invitations(updated)
                    }
                }
            }, top = 10)
            body.put(label("New members can see past bills. Their share starts with the next bill.",
                14, 400, MUTED), top = 10)
        }
        val result = col()
        for (person in g.people) {
            val line = row().apply {
                gravity = Gravity.CENTER_VERTICAL
                minimumHeight = dp(45)
            }
            line.put(label(if (person == g.me) "$person (you)" else person), 0, weight = 1f)
            if (owner && person != g.me) {
                line.put(label("Invite", 16, 600, BLUE, true).apply {
                    tap {
                        confirm("Invite $person?", "Anyone with this code can read the entire group history. It replaces any previous phone and agent keys for $person.") {
                            body.removeView(result)
                            result.removeAllViews()
                            task({ issue(g, person, agent = false) }) { code ->
                                if (dialog.isShowing) {
                                    body.addView(result, body.indexOfChild(line) + 1)
                                    result.put(label("Invitation ready for $person", 15, 500, BLUE), top = 15)
                                    privateShare(result, code)
                                }
                            }
                        }
                    }
                }, 80, 48, left = 12)
            }
            body.put(line, top = 6)
        }
    }
}

fun MainActivity.agents(g: Group) {
    val server = g.server ?: return shareGroup(g)
    sheet("Agent access") { body, dialog ->
        body.put(label(g.name, 18, 600), top = 15)
        body.put(label("Anyone with this key can read the group history and add expenses as you without another prompt. They can’t edit, settle up or invite people. A new key replaces your old one.",
            15, 400, MUTED), top = 12)
        val result = col()
        fun createKey() {
            result.removeAllViews()
            task({ issue(g, g.me, agent = true) }) { code ->
                if (dialog.isShowing) {
                    result.put(label("Use the key as a bearer token in your MCP client. Any previous key has expired.",
                        15, 500, BLUE), top = 15)
                    result.put(label("MCP server", 14, 700), top = 15)
                    result.put(label("$server/mcp", 14).apply {
                        setTextIsSelectable(true)
                        background = shape(FIELD, 18)
                        setPadding(dp(16), dp(14), dp(16), dp(14))
                    }, top = 10)
                    result.put(button("Share bearer key") { shareText(code.substringAfter('#')) }, top = 15)
                    result.put(label("For a local stdio connection, use the complete private code as TABFOLD_CODE.",
                        13, 400, MUTED), top = 15)
                    privateShare(result, code)
                }
            }
        }
        body.put(button("Create agent key", true) {
            secure(AlertDialog.Builder(this)
                .setTitle("Allow AI access to ${g.name}?")
                .setMessage("Sharing this key lets a third-party AI provider read names, balances and all past and future entries. It can add expenses as you. Revoking access won’t erase copies it kept. By continuing, you confirm everyone agrees.")
                .setNegativeButton("Cancel", null)
                .setPositiveButton("Allow access") { _, _ -> createKey() }
                .create())
        }, top = 15)
        body.put(button("Revoke agent access") {
            result.removeAllViews()
            task({ issue(g, g.me, agent = true, revoke = true) }) {
                result.put(label("Agent disconnected.", 15, 500, BLUE), top = 15)
            }
        }, top = 15)
        body.put(result)
    }
}

private fun MainActivity.privateShare(body: LinearLayout, code: String) {
    body.put(button("Share private code") { shareText(code) }, top = 15)
    body.put(label("Anyone with this code has access. Send it privately.", 13, 400, MUTED), top = 12)
}
