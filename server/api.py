"""Single-host ledger. Serve behind HTTPS outside loopback."""
import hashlib
import hmac
import json
import os
import secrets
import sqlite3
from contextlib import contextmanager
from time import time
from typing import Literal
from unicodedata import normalize
from uuid import UUID

from fastapi import FastAPI, Header, HTTPException
from pydantic import BaseModel, ConfigDict, Field

app = FastAPI(title="edensplit", docs_url=None, redoc_url=None)
DB = os.environ.get("TABFOLD_DB", "tabfold.sqlite")
LIMIT = 9_999_999_999


class Strict(BaseModel):
    model_config = ConfigDict(strict=True, extra="forbid", allow_inf_nan=False)


class Entry(Strict):
    id: str = Field(max_length=36)
    title: str = Field(min_length=1, max_length=100)
    amount: int = Field(gt=0, le=LIMIT)
    payer: str
    shares: dict[str, int]
    recipient: str | None = None
    replaces: str | None = None
    date: float = Field(ge=0, le=253402300799)
    author: str = ""
    agent: bool = False
    kind: Literal["Expense", "Income", "Transfer"] | None = None
    icon: str | None = Field(default=None, max_length=50)
    originalCurrency: Literal["USD", "EUR", "GBP", "CAD", "NZD", "AUD", "INR"] | None = None
    originalAmount: int | None = Field(default=None, gt=0, le=LIMIT)
    recordedAt: float | None = Field(default=None, ge=0, le=253402300799)


class Group(Strict):
    id: str = Field(max_length=36)
    name: str = Field(min_length=1, max_length=60)
    currency: Literal["USD", "EUR", "GBP", "CAD", "NZD", "AUD", "INR"]
    people: list[str] = Field(min_length=1, max_length=50)
    me: str
    entries: list[Entry] = Field(default_factory=list, max_length=100000)
    archived: bool = False
    sample: bool = False
    icon: str | None = Field(default=None, max_length=40)


class Grant(Strict):
    person: str
    agent: bool
    revoke: bool = False


class Member(Strict):
    person: str = Field(min_length=1, max_length=40)


def member_name(value):
    return normalize("NFC", value).upper().lower()


def check(ok, message="Invalid entry.", status=400):
    if not ok:
        raise HTTPException(status, message)


def valid_id(value):
    try:
        return str(UUID(value)) == value.lower()
    except ValueError:
        return False


@contextmanager
def transaction():
    db = sqlite3.connect(DB, timeout=10)
    try:
        with db:
            db.execute("BEGIN IMMEDIATE")
            db.execute("CREATE TABLE IF NOT EXISTS books(id TEXT PRIMARY KEY, body TEXT NOT NULL)")
            db.execute("""CREATE TABLE IF NOT EXISTS grants(
              digest TEXT PRIMARY KEY, book TEXT, person TEXT, agent INTEGER,
              UNIQUE(book,person,agent))""")
            yield db
    finally:
        db.close()


def digest(token):
    return hashlib.sha256(token.encode()).hexdigest()


def authorize(db, header):
    token = header.removeprefix("Bearer ")
    row = db.execute("""SELECT body,person,agent FROM books JOIN grants ON book=id
                        WHERE digest=?""", (digest(token),)).fetchone()
    check(header.startswith("Bearer ") and row, "Invalid or revoked key.", 401)
    group = json.loads(row[0])
    group["me"] = row[1]
    return group, bool(row[2])


def issue(db, group, person, agent, revoke=False):
    db.execute("DELETE FROM grants WHERE book=? AND person=? AND (agent=? OR ?=0)",
               (group["id"], person, agent, agent))
    token = ""
    if not revoke:
        token = secrets.token_urlsafe(32)
        db.execute("INSERT INTO grants VALUES (?,?,?,?)", (digest(token), group["id"], person, agent))
    return {"token": token}


def validate(entry, people, previous, replaced):
    check(valid_id(entry.id) and entry.title.strip() and entry.payer in people)
    check(entry.id not in previous and entry.author in people)
    check((entry.originalCurrency is None) == (entry.originalAmount is None))
    check(entry.kind is None or (entry.kind == "Transfer") == (entry.recipient is not None))
    if entry.recipient is not None:
        check(not entry.shares and entry.recipient in people and entry.recipient != entry.payer)
        check(entry.replaces is None)
    else:
        check(entry.shares and set(entry.shares) <= people and min(entry.shares.values()) >= 0)
        check(sum(entry.shares.values()) == entry.amount, "Shares must equal the total.")
        if entry.replaces is not None:
            check(entry.replaces in previous and entry.replaces not in replaced
                  and not previous[entry.replaces].get("recipient"), "Entry already changed or missing.", 409)
            replaced.add(entry.replaces)
    previous[entry.id] = entry.model_dump()


@app.post("/groups")
def create(group: Group, authorization: str = Header("")):
    key = os.environ.get("TABFOLD_SETUP", "")
    check(len(key) >= 24 and hmac.compare_digest(authorization.encode(), ("Bearer " + key).encode()),
          "Invalid host setup code.", 401)
    people = set(group.people)
    check(valid_id(group.id) and group.people[0] == group.me and group.name.strip())
    check(len(set(member_name(p) for p in people)) == len(group.people))
    check(all(0 < len(p) <= 40 and p.strip() == p for p in people))
    previous, replaced = {}, set()
    for e in group.entries:
        validate(e, people, previous, replaced)
    with transaction() as db:
        check(not db.execute("SELECT 1 FROM books WHERE id=?", (group.id,)).fetchone(),
              "Already shared on this host.", 409)
        db.execute("INSERT INTO books VALUES (?,?)", (group.id, group.model_dump_json()))
        return issue(db, group.model_dump(), group.me, False)


@app.get("/group")
def read(authorization: str = Header("")):
    with transaction() as db:
        return authorize(db, authorization)[0]


@app.post("/members")
def add_member(request: Member, authorization: str = Header("")):
    # Read and append under the same write lock as expenses. Existing shares
    # and membership order are immutable, including when two requests race.
    with transaction() as db:
        group, agent = authorize(db, authorization)
        people = group["people"]
        check(not agent and group["me"] == people[0], "Permission denied.", 403)
        person = request.person
        check(person.strip() == person, "Check the member name.", 422)
        if person in people[1:]:
            return group
        check(member_name(person) not in {member_name(p) for p in people},
              "That name is already in use.", 409)
        check(len(people) < 50, "A group can have up to 50 people.", 409)
        people.append(person)
        db.execute("UPDATE books SET body=? WHERE id=?", (json.dumps(group), group["id"]))
        return group


@app.post("/keys")
def grant(request: Grant, authorization: str = Header("")):
    with transaction() as db:
        group, agent = authorize(db, authorization)
        owner = group["people"][0]
        if request.agent:
            allowed = request.person == group["me"]
        else:
            allowed = group["me"] == owner and request.person in group["people"][1:]
        check(not agent and allowed, "Permission denied.", 403)
        return issue(db, group, request.person, request.agent, request.revoke)


@app.post("/entries")
def append(entry: Entry, authorization: str = Header("")):
    with transaction() as db:
        g, agent = authorize(db, authorization)
        check(not agent or (entry.kind in (None, "Expense") and entry.payer == g["me"] and entry.recipient is None and entry.replaces is None),
              "Agents may only add their own expenses.", 403)
        entry.author, entry.agent = g["me"], agent
        entries = g["entries"]
        previous = {e["id"]: e for e in entries}
        if entry.id in previous:
            saved = Entry.model_validate(previous[entry.id])
            entry.recordedAt = saved.recordedAt
            check(saved == entry, "Request ID already used.", 409)
            return g
        check(len(entries) < 100000 and entry.date <= time() + 86400)
        validate(entry, set(g["people"]), previous, {e.get("replaces") for e in entries})
        if entry.recipient and entry.kind != "Transfer":
            balance = dict.fromkeys(g["people"], 0)
            replaced = {e.get("replaces") for e in entries}
            for e in entries:
                if e["id"] in replaced:
                    continue
                sign = -1 if e.get("kind") == "Income" else 1
                balance[e["payer"]] += sign * e["amount"]
                for p, share in e["shares"].items():
                    balance[p] -= sign * share
                if e.get("recipient"):
                    balance[e["recipient"]] -= e["amount"]
            check(entry.amount <= min(-balance[entry.payer], balance[entry.recipient]),
                  "Balances have changed. Check the group first.", 409)
        entry.recordedAt = time()
        entries.append(entry.model_dump())
        db.execute("UPDATE books SET body=? WHERE id=?", (json.dumps(g), g["id"]))
        return g
