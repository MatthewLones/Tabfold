import { test } from "node:test";
import assert from "node:assert/strict";
import { validateGroup, appendEntry, netBalances, addMember } from "./ledger.mjs";

const id = n => "0BE37043-162B-4630-93EC-" + String(n).padStart(12, "0");
const book = { id: id(1), name: "Camp ☀️", currency: "CAD", people: ["Ada", "Ben"], me: "Ada" };
const bill = { id: id(2), title: "Lunch", amount: 101, date: 1000, shares: { Ada: 51, Ben: 50 }, payer: "Ada" };
const payment = { ...bill, id: id(3), payer: "Ben", recipient: "Ada", amount: 50, shares: {} };
const reject = (status, fn) => assert.throws(fn, { status });

test("import validates the entire ordered history, preserving client data", () => {
  const original = { ...bill, author: "Ada", agent: true, icon: "🍜" };
  const corrected = { ...bill, author: "Ben", id: id(4), replaces: original.id, date: 200, recordedAt: 1500 };
  const input = { ...book, entries: [original, corrected, { ...payment, author: "Ada" }] };
  const before = structuredClone(input);
  const g = validateGroup(input);
  assert.deepEqual(input, before);
  assert.deepEqual(g.entries.map(e => e.date), [1000, 200, 1000]);
  assert.deepEqual(g.entries.map(e => e.recordedAt), [null, 1500, null]);
  assert.equal(g.entries[0].agent, true);
  assert.deepEqual(netBalances(g), { Ada: 0, Ben: 0 });
  assert.deepEqual(validateGroup(g), g);
  g.entries[0].shares.Ada = 1;
  g.people.pop();
  assert.deepEqual(input, before);
  reject(409, () => validateGroup({ ...book, entries: [corrected, original] }));
  reject(400, () => validateGroup({ ...book, entries: [original, original] }));
  reject(400, () => validateGroup({ ...book, entries: [bill] }));
});

test("group creation requires owner, distinct members and no credentials", () => {
  for (const patch of [
    { me: "Ben" }, { id: "bad" }, { name: "  " }, { people: ["Ada", "ADA"] },
    { people: ["Ada", "Ben "] }, { people: ["Ada", "Céline", "Ce\u0301line"] },
  ]) reject(400, () => validateGroup({ ...book, ...patch }));
  for (const patch of [
    { server: "private" }, { currency: "XXX" }, { entries: null }, { people: [] },
    { archived: 0 }, { sample: null }, { icon: "🌻".repeat(41) },
  ]) reject(422, () => validateGroup({ ...book, ...patch }));
});

test("an owner can start alone, add members and retry without altering previous splits", () => {
  const solo = validateGroup({ ...book, people: ["Ada"] });
  solo.entries.push(appendEntry(solo, { ...bill, shares: { Ada: 101 } }, false));
  const before = structuredClone(solo);
  const people = addMember(solo, { person: "Ben" }, false);
  assert.deepEqual(solo, before);
  assert.deepEqual(people, ["Ada", "Ben"]);
  const group = { ...solo, people };
  assert.equal(addMember(group, { person: "Ben" }, false), people);
  assert.deepEqual(netBalances(group), { Ada: 0, Ben: 0 });
  assert.deepEqual(validateGroup(group).entries, before.entries);
  assert.deepEqual(addMember(group, { person: "Jo" }, false), ["Ada", "Ben", "Jo"]);
});

test("only owner phones can append unique names up to capacity", () => {
  const group = validateGroup(book);
  const add = person => addMember(group, { person }, false);
  reject(403, () => addMember(group, { person: "Jo" }, true));
  reject(403, () => addMember({ ...group, me: "Ben" }, { person: "Jo" }, false));
  reject(403, () => addMember({ ...group, me: "Ben" }, { person: "Ben" }, false));
  for (const name of ["Ada", "ada", "BEN"]) reject(409, () => add(name));
  for (const name of [null, "", " ", 4, "Jo ", "J".repeat(41)]) reject(422, () => add(name));
  reject(422, () => addMember(group, { person: "Joe", agent: false }, false));
  group.people = add("Céline");
  reject(409, () => add("Ce\u0301LINE"));
  while (group.people.length < 50) group.people = add("Member " + group.people.length);
  assert.equal(add("Member 49"), group.people);
  reject(409, () => add("One more"));
});

test("entry validation rejects malformed requests, shares and cross-member claims", () => {
  const group = validateGroup(book);
  for (const patch of [
    { shares: { Ada: 100 } }, { shares: { Ada: 102, Ben: -1 } }, { shares: { Sam: 101 } },
    { id: "bad" }, { title: " " }, { originalCurrency: "USD" }, { originalAmount: 30 },
    { kind: "Transfer" }, { recipient: "Ada" }, { payer: "Oscar" }, { date: Date.now() / 1000 + 90_000 },
  ]) reject(400, () => appendEntry(group, { ...bill, ...patch }, false));
  for (const patch of [
    { amount: 0 }, { amount: 1.02 }, { amount: 10_000_000_000 }, { amount: true },
    { date: null }, { date: Infinity }, { date: -2 }, { title: "🍜".repeat(101) },
    { shares: [] }, { shares: { Ada: "101" } }, { kind: "income" }, { recordedAt: NaN },
    { originalCurrency: "GBP", originalAmount: -2 }, { token: "bad" },
  ]) reject(422, () => appendEntry(group, { ...bill, ...patch }, false));
  assert.deepEqual(group.entries, []);
});

test("authors and times come from server, exact retries work even after correction", () => {
  const group = validateGroup(book);
  const request = { ...bill, agent: true, author: "Ben", recordedAt: 1, originalCurrency: "USD", originalAmount: 78 };
  const first = appendEntry(group, request, false);
  assert.equal(first.agent, false);
  assert.equal(first.author, "Ada");
  assert.ok(first.recordedAt > 1);
  assert.equal(request.recordedAt, 1);
  assert.deepEqual(group.entries, []);
  group.entries.push(first);
  const correction = { ...bill, title: "Brunch", id: id(4), replaces: bill.id };
  group.entries.push(appendEntry(group, correction, false));
  assert.equal(appendEntry(group, { ...request, shares: { Ben: 50, Ada: 51 } }, false), null);
  assert.equal(appendEntry(group, correction, false), null);
  reject(409, () => appendEntry(group, bill, false));
  reject(409, () => appendEntry(group, { ...request, shares: { Ada: 101 } }, false));
  reject(409, () => appendEntry(group, { ...correction, id: id(5) }, false));
  reject(409, () => appendEntry({ ...group, me: "Ben" }, request, false));
  assert.equal(appendEntry(group, { ...correction, id: id(5), replaces: id(4) }, false).replaces, id(4));
});

test("agent keys add their own bills only", () => {
  const group = validateGroup(book);
  for (const patch of [
    { payer: "Ben" }, { replaces: id(4) }, { kind: "Income" }, { recipient: "Ben", shares: {} },
  ]) reject(403, () => appendEntry(group, { ...bill, ...patch }, true));
  reject(403, () => appendEntry({ ...group, me: "Bob" }, bill, false));
  const first = appendEntry(group, { ...bill, agent: false, author: "Ben" }, true);
  assert.equal(first.agent, true);
  assert.equal(first.author, "Ada");
  group.entries.push(first);
  reject(409, () => appendEntry(group, bill, false));
  assert.equal(appendEntry(group, bill, true), null);
});

test("stale reimbursement fails, manual transfers allow independent payments", () => {
  const group = validateGroup(book);
  reject(409, () => appendEntry(group, payment, false));
  group.entries.push(appendEntry(group, bill, false));
  assert.deepEqual(netBalances(group), { Ada: 50, Ben: -50 });
  reject(409, () => appendEntry(group, { ...payment, amount: 51 }, false));
  group.entries.push(appendEntry(group, payment, false));
  assert.deepEqual(netBalances(group), { Ada: 0, Ben: 0 });
  assert.equal(appendEntry(group, payment, false), null);
  reject(409, () => appendEntry(group, { ...payment, id: id(4) }, false));
  reject(409, () => appendEntry(group, { ...bill, id: id(5), replaces: payment.id }, false));
  group.entries.push(appendEntry(group, { ...payment, kind: "Transfer", id: id(6) }, false));
  assert.deepEqual(netBalances(group), { Ada: -50, Ben: 50 });
});

test("income and corrections invert the correct party's debt", () => {
  const group = validateGroup(book);
  group.entries.push(appendEntry(group, bill, false));
  group.entries.push(appendEntry(group, { ...bill, id: id(5), replaces: bill.id, kind: "Income" }, false));
  assert.deepEqual(netBalances(group), { Ada: -50, Ben: 50 });
  reject(409, () => appendEntry(group, payment, false));
  group.entries.push(appendEntry(group, { ...payment, payer: "Ada", recipient: "Ben" }, false));
  assert.deepEqual(netBalances(group), { Ada: 0, Ben: 0 });
});

test("names colliding with JS built-ins are ordinary participants", () => {
  const group = validateGroup({ ...book, people: ["__proto__", "constructor"], me: "__proto__" });
  const shares = JSON.parse('{"__proto__":51, "constructor":50}');
  const expense = { ...bill, payer: "__proto__", shares };
  group.entries.push(appendEntry(group, expense, false));
  assert.equal(appendEntry(group, expense, false), null);
  assert.deepEqual(netBalances(group), { ["__proto__"]: 50, constructor: -50 });
});
