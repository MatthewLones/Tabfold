// The same wire format and append-only accounting rules as server/api.py.
const currencies = new Set(["USD", "EUR", "GBP", "CAD", "NZD", "AUD", "INR"]);
const entryFields = new Set([
  "id", "title", "amount", "payer", "shares", "recipient", "replaces", "date", "author",
  "agent", "recordedAt", "kind", "icon", "originalCurrency", "originalAmount",
]);
const groupFields = new Set([
  "id", "name", "currency", "people", "me", "entries", "archived", "sample", "icon",
]);
const uuid = /^[a-f0-9]{8}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{12}$/i;
const maxEntries = 100_000;

function check(ok, status = 400, message = "Invalid entry.") {
  if (!ok) throw Object.assign(new Error(message), { status });
}

function record(value, fields) {
  check(value !== null && typeof value === "object" && !Array.isArray(value), 422);
  check(Object.getPrototypeOf(value) === Object.prototype || Object.getPrototypeOf(value) === null, 422);
  if (fields) check(Object.keys(value).every(k => fields.has(k)), 422);
}

function text(value, max, min = 0) {
  return typeof value === "string" && value.length >= min &&
    value.length <= max * 2 && [...value].length <= max && !/[\uD800-\uDFFF]/u.test(value);
}

function cents(value) {
  return Number.isSafeInteger(value) && value > 0 && value <= 9_999_999_999;
}

function timestamp(value) {
  return Number.isFinite(value) && value >= 0 && value <= 253_402_300_799;
}

function parseEntry(input) {
  record(input, entryFields);
  const {
    id, title, amount, payer, shares, recipient = null, replaces = null, date,
    author = "", agent = false, recordedAt = null, kind = null, icon = null,
    originalCurrency = null, originalAmount = null,
  } = input;
  check(text(id, 36) && text(title, 100, 1) && cents(amount) && text(payer, 40), 422);
  check(timestamp(date) && (recordedAt === null || timestamp(recordedAt)), 422);
  check(text(author, 40) && typeof agent === "boolean", 422);
  check(recipient === null || text(recipient, 40), 422);
  check(replaces === null || text(replaces, 36), 422);
  check([null, "Expense", "Income", "Transfer"].includes(kind), 422);
  check(icon === null || text(icon, 50), 422);
  check(originalCurrency === null || currencies.has(originalCurrency), 422);
  check(originalAmount === null || cents(originalAmount), 422);
  record(shares);
  check(Object.values(shares).every(Number.isSafeInteger), 422);
  return {
    id, title, amount, payer, shares: { ...shares }, recipient, replaces, date, author, agent,
    recordedAt, kind, icon, originalCurrency, originalAmount,
  };
}

function validateEntry(entry, people, previous, replaced) {
  const { id, title, payer, author, kind, shares, recipient, replaces, amount } = entry;
  check(uuid.test(id) && title.trim() && !previous.has(id));
  check(people.has(payer) && people.has(author));
  check((entry.originalCurrency === null) === (entry.originalAmount === null));
  check(kind === null || (kind === "Transfer") === (recipient !== null));
  if (recipient !== null) {
    check(!Object.keys(shares).length && people.has(recipient) && recipient !== payer && replaces === null);
    return;
  }
  let total = 0;
  for (const [person, share] of Object.entries(shares)) {
    check(people.has(person) && share >= 0 && share <= amount);
    total += share;
  }
  check(total === amount, 400, "Shares must equal the total.");
  if (replaces !== null) {
    check(previous.has(replaces) && !previous.get(replaces).recipient && !replaced.has(replaces),
      409, "Entry already changed or missing.");
  }
}

// Use own properties even for names like "constructor" and "__proto__".
export function netBalances(group) {
  const net = Object.fromEntries(group.people.map(person => [person, 0]));
  const replaced = new Set(group.entries.map(e => e.replaces));
  for (const e of group.entries) {
    if (replaced.has(e.id)) continue;
    const sign = e.kind === "Income" ? -1 : 1;
    net[e.payer] += sign * e.amount;
    for (const [person, share] of Object.entries(e.shares)) net[person] -= sign * share;
    if (e.recipient) net[e.recipient] -= e.amount;
  }
  return net;
}

// Swift treats canonically equivalent strings as identical dictionary keys.
const memberName = name => name.normalize("NFC").toUpperCase().toLowerCase();

export function validateGroup(input) {
  record(input, groupFields);
  const { id, name, currency, people, me, entries = [], archived = false, sample = false, icon = null } = input;
  check(text(id, 36) && text(name, 60, 1) && currencies.has(currency) && text(me, 40), 422);
  check(Array.isArray(people) && people.length >= 1 && people.length <= 50, 422);
  check(Array.isArray(entries) && entries.length <= maxEntries, 422);
  check(typeof archived === "boolean" && typeof sample === "boolean", 422);
  check(icon === null || text(icon, 40), 422);
  check(uuid.test(id) && name.trim() && people[0] === me);
  const names = new Set();
  for (const person of people) {
    check(text(person, 40, 1) && person.trim() === person);
    names.add(memberName(person));
  }
  check(names.size === people.length);
  const roster = new Set(people);
  const previous = new Map();
  const replaced = new Set();
  for (const item of entries) {
    const entry = parseEntry(item);
    validateEntry(entry, roster, previous, replaced);
    previous.set(entry.id, entry);
    if (entry.replaces !== null) replaced.add(entry.replaces);
  }
  return { id, name, currency, people: [...people], me, entries: [...previous.values()], archived, sample, icon };
}

// Only the roster can change. An exact retry is a no-op and never rotates
// invitations, even when the previous request filled the last available seat.
export function addMember(group, input, agent) {
  const { people, me } = group;
  check(agent === false && me === people[0], 403, "Permission denied.");
  record(input, new Set(["person"]));
  const { person } = input;
  check(text(person, 40, 1) && person.trim() === person, 422, "Check the member name.");
  if (people.slice(1).includes(person)) return people;
  const key = memberName(person);
  check(!people.some(name => memberName(name) === key), 409, "That name is already in use.");
  check(people.length < 50, 409, "A group can have up to 50 people.");
  return [...people, person];
}

function isRetry(entry, saved) {
  // Share dictionaries may be sent in a different order on each attempt.
  for (const key of entryFields) {
    if (key !== "recordedAt" && key !== "shares" && entry[key] !== saved[key]) return false;
  }
  return Object.keys(entry.shares).length === Object.keys(saved.shares).length &&
    Object.entries(entry.shares).every(([p, share]) => Object.hasOwn(saved.shares, p) && saved.shares[p] === share);
}

// The caller obtains me and agent from the grant inside the same transaction as the append.
export function appendEntry(group, input, agent) {
  check(typeof agent === "boolean" && group.people.includes(group.me), 403, "Permission denied.");
  const entry = parseEntry(input);
  check(!agent || ((entry.kind === null || entry.kind === "Expense") &&
    entry.payer === group.me && entry.recipient === null && entry.replaces === null),
    403, "Agents may only add their own expenses.");
  entry.author = group.me;
  entry.agent = agent;
  const previous = new Map();
  const replaced = new Set();
  for (const saved of group.entries) {
    if (saved.id === entry.id) {
      check(isRetry(entry, parseEntry(saved)), 409, "Request ID already used.");
      return null;
    }
    previous.set(saved.id, saved);
    if (saved.replaces) replaced.add(saved.replaces);
  }
  const now = Date.now() / 1000;
  check(group.entries.length < maxEntries && entry.date <= now + 86_400);
  validateEntry(entry, new Set(group.people), previous, replaced);
  if (entry.recipient !== null && entry.kind !== "Transfer") {
    const balance = netBalances(group);
    check(entry.amount <= Math.min(-balance[entry.payer], balance[entry.recipient]),
      409, "Balances have changed. Check the group first.");
  }
  entry.recordedAt = now;
  return entry;
}
