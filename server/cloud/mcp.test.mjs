import test from "node:test";
import assert from "node:assert/strict";
import { appendEntry } from "./ledger.mjs";
import { mcp } from "./mcp.mjs";

const rpc = (method, params) => ({ jsonrpc: "2.0", id: 0, method, params });
const tool = (name, args) => rpc("tools/call", { name, arguments: args });
const bill = {
  title: "Museum", amount_cents: 2500, currency: "EUR",
  request_id: "c7e3ac02-af36-4a3d-aec5-d5475fed8215", occurred_at: "2025-01-22T16:00:00+01:00",
};

function setup() {
  const group = { name: "Porto", currency: "EUR", me: "A", people: ["A", "B", "C"], entries: [] };
  const append = input => {
    const entry = appendEntry(group, input, true);
    if (entry) group.entries.push(entry);
    return group;
  };
  function call(name, args) {
    const { result } = mcp(tool(name, args), group, append);
    assert.equal(result.isError, false);
    assert.deepEqual(result.structuredContent, JSON.parse(result.content[0].text));
    return result.structuredContent;
  }
  return { group, append, call };
}

test("initialization, notifications, discovery and invalid JSON-RPC messages", () => {
  const version = "2025-06-18";
  const start = mcp(rpc("initialize", { protocolVersion: version }));
  assert.equal(start.id, 0);
  assert.equal(start.result.protocolVersion, version);
  assert.ok(start.result.capabilities.tools);
  assert.equal(mcp(rpc("initialize", { protocolVersion: "unknown" })).result.protocolVersion, "2025-11-25");
  assert.equal(mcp({ jsonrpc: "2.0", method: "notifications/initialized" }), null);
  assert.deepEqual(mcp(rpc("ping")).result, {});
  assert.deepEqual(mcp(rpc("tools/list")).result.tools.map(t => t.name), ["balances", "history", "add_expense"]);
  assert.equal(mcp(null).error.code, -32600);
  assert.equal(mcp(rpc("unknown")).error.code, -32601);
  assert.equal(mcp(tool("transfer", {})).error.code, -32602);
  assert.equal(mcp(tool("add_expense", { ...bill, payer: "B" })).error.code, -32602);
});

test("original sequence, participant order, member scope and idempotency", () => {
  const { group, call, append } = setup();
  const saved = call("add_expense", bill);
  assert.deepEqual(saved, call("add_expense", bill));
  assert.equal(saved.saved.agent, true);
  assert.equal(saved.saved.date, Date.parse("2025-01-22T15:00:00Z") / 1000);
  assert.deepEqual(call("balances").cents, { A: 1666, B: -833, C: -833 });
  const retry = mcp(tool("add_expense", { ...bill, amount_cents: 500 }), group, append);
  assert.equal(retry.result.isError, true);
  group.me = "B";
  const backdated = call("add_expense", { ...bill, request_id: "12b43834-ed29-4297-bbdc-ec222810d977",
    amount_cents: 5, occurred_at: "2025-01-02T13:00:00.123456Z", participants: ["C", "A"] });
  assert.equal(backdated.sequence, 2);
  assert.equal(backdated.saved.date, Date.parse("2025-01-02T13:00:00Z") / 1000 + .123456);
  assert.equal(backdated.saved.payer, "B");
  assert.equal(backdated.saved.author, "B");
  assert.deepEqual(backdated.saved.shares, { A: 3, C: 2 });
  assert.deepEqual(call("history", { offset: 1 }), {
    total: 2, currency: "EUR", first_sequence: 2, entries: [backdated.saved],
  });
  assert.equal(call("history", { offset: 2 }).first_sequence, null);
  assert.deepEqual(call("history", { limit: 1 }).entries, [saved.saved]);
});

test("corrections, income and payments affect balances without losing original events", () => {
  const { group, call } = setup();
  const original = call("add_expense", bill).saved;
  for (const patch of [
    { replaces: original.id, amount: 600, shares: { A: 300, B: 300 } },
    { kind: "Income", amount: 100, shares: { B: 100 } },
    { payer: "B", recipient: "A", amount: 150, shares: {} },
  ]) {
    group.entries.push(appendEntry(group, { ...original, id: crypto.randomUUID(), ...patch }, false));
  }
  assert.deepEqual(call("balances").cents, { A: 50, B: -50, C: 0 });
  assert.equal(call("history").total, 4);
});

test("reject invalid or unacknowledged writes before calling append, keep internals private", () => {
  const { group } = setup();
  let writes = 0;
  const append = () => { writes++; throw Error("private database details"); };
  for (const patch of [
    { participants: [] }, { participants: ["A", "A"] }, { participants: ["D"] },
    { title: " " }, { amount_cents: 1.5 }, { amount_cents: 0 }, { currency: "CAD" },
    { occurred_at: "2025-02-30T13:00:00Z" }, { occurred_at: "2025-01-22T14:00:00" },
    { request_id: "123" },
  ]) assert.equal(mcp(tool("add_expense", { ...bill, ...patch }), group, append).result.isError, true);
  for (const args of [{ offset: -1 }, { limit: 0 }, { limit: 101 }, { limit: 1.1 }]) {
    assert.equal(mcp(tool("history", args), group, append).result.isError, true);
  }
  const request = tool("add_expense", bill);
  delete request.id;
  assert.equal(mcp(request, group, append), null);
  assert.equal(writes, 0);
  const failure = mcp(tool("add_expense", bill), group, append);
  assert.equal(writes, 1);
  assert.equal(failure.result.isError, true);
  assert.doesNotMatch(JSON.stringify(failure), /private database/);
});
