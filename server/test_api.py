import os
import secrets
import tempfile
import unittest
from concurrent.futures import ThreadPoolExecutor
from uuid import uuid4

from fastapi.testclient import TestClient
import api


def auth(value):
    return {"Authorization": "Bearer " + value}


class LedgerTest(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        api.DB = self.temp.name + "/test.sqlite"
        os.environ["TABFOLD_SETUP"] = secrets.token_urlsafe(32)
        self.client = TestClient(api.app)
        self.group = dict(id=str(uuid4()), name="Trip", currency="EUR", people=["A", "B"], me="A")
        self.host = auth(os.environ["TABFOLD_SETUP"])
        self.owner = auth(self.client.post("/groups", headers=self.host, json=self.group).json()["token"])
        self.bill = dict(id=str(uuid4()), title="Lunch", payer="A", date=1000, amount=101, shares={"A":51,"B":50})

    def grant(self, who, agent):
        return auth(self.client.post("/keys", headers=self.owner, json=dict(person=who, agent=agent)).json()["token"])

    def send(self, headers, status=200, **changes):
        r = self.client.post("/entries", headers=headers, json=self.bill | changes)
        self.assertEqual(r.status_code, status, r.text)
        return r.json()

    def test_retries_and_history(self):
        stamp = self.send(self.owner, recordedAt=5)["entries"][0]["recordedAt"]
        self.assertGreater(stamp, 5)
        self.assertEqual(self.send(self.owner)["entries"][0]["recordedAt"], stamp)
        self.assertEqual(len(self.send(self.owner)["entries"]), 1)
        self.send(self.owner, 409, title="Another")
        correction = dict(id=str(uuid4()), replaces=self.bill["id"], title="Brunch")
        self.assertEqual(len(self.send(self.owner, **correction)["entries"]), 2)
        self.send(self.owner, 409, replaces=self.bill["id"], id=str(uuid4()))
        pay = dict(id=str(uuid4()), payer="B", shares={}, recipient="A", amount=50)
        self.assertEqual(len(self.send(self.owner, **pay)["entries"]), 3)
        self.send(self.owner, 409, **(pay | {"id":str(uuid4())}))

    def test_credential_scope(self):
        self.send({}, 401)
        a = self.grant("A", True)
        b = self.grant("B", False)
        self.assertEqual(self.client.get("/group", headers=b).json()["me"], "B")
        self.send(a, 403, payer="B")
        self.send(a, 403, recipient="B", shares={})
        self.send(a, 403, replaces=str(uuid4()))
        self.assertTrue(self.send(a)["entries"][0]["agent"])
        for key in [a, b]:
            self.assertEqual(self.client.post("/keys", headers=key, json=dict(person="A", agent=True)).status_code,403)
        self.client.post("/keys", headers=self.owner, json=dict(person="A", agent=True, revoke=True))
        self.send(a, 401)
        self.assertEqual(self.client.get("/group", headers=b).status_code, 200)

    def test_income_and_transfer(self):
        self.send(self.grant("A", True), 403, kind="Income")
        self.send(self.owner, 400, kind="Transfer")
        self.send(self.owner, 400, originalCurrency="USD")
        self.send(self.owner, kind="Income", originalCurrency="USD", originalAmount=70, icon="gift.fill")
        payment = dict(id=str(uuid4()), payer="A", shares={}, recipient="B", amount=50)
        self.assertEqual(len(self.send(self.owner, **payment)["entries"]), 2)
        # A manual transfer can be recorded even after debts are settled.
        self.send(self.owner, kind="Transfer", **(payment | {"id":str(uuid4())}))

    def test_validation(self):
        self.send(self.owner, 400, shares={"A":100})
        self.send(self.owner, 400, shares={"C":101})
        self.send(self.owner, 400, shares={"A":102,"B":-1})
        self.send(self.owner, 422, amount=1.01)
        self.send(self.owner, 422, amount=-101)
        self.send(self.owner, 400, id="bad")
        self.send(self.owner, 400, title=" ")
        self.assertFalse(self.client.get("/group", headers=self.owner).json()["entries"])

    def test_isolation(self):
        other = self.group | {"id": str(uuid4())}
        key = self.client.post("/groups", headers=self.host, json=other).json()["token"]
        self.send(self.owner)
        self.assertEqual(self.client.get("/group", headers=auth(key)).json()["entries"], [])

    def test_start_alone_and_expand(self):
        group = self.group | {"id": str(uuid4()), "people": ["A"]}
        owner = auth(self.client.post("/groups", headers=self.host, json=group).json()["token"])
        bill = self.send(owner, shares={"A": 101})["entries"][0]
        initial = self.client.post("/members", headers=owner, json={"person": "B"}).json()
        self.assertEqual(initial["people"], ["A", "B"])
        self.assertEqual(initial["me"], "A")
        self.assertEqual(initial["entries"], [bill])
        key = self.client.post("/keys", headers=owner, json=dict(person="B", agent=False))
        member = auth(key.json()["token"])
        self.assertEqual(self.client.post("/members", headers=owner, json={"person": "B"}).json(), initial)
        self.assertEqual(self.client.get("/group", headers=member).json(), initial | {"me": "B"})
        self.assertEqual(self.send(member, id=str(uuid4()))["entries"][0], bill)

    def test_add_member_permissions_and_validation(self):
        def add(key, name):
            return self.client.post("/members", headers=key, json={"person": name}).status_code
        self.assertEqual(add({}, "C"), 401)
        member = self.grant("B", False)
        other = self.client.post("/keys", headers=member, json={"person": "B", "agent": True})
        for key in [member, self.grant("A", True), auth(other.json()["token"])]:
            self.assertEqual(add(key, "C"), 403)
            self.assertEqual(add(key, "B"), 403)
        self.assertEqual(add(self.owner, "Céline"), 200)
        for name in ["A", "a", "b", "Ce\u0301LINE"]:
            self.assertEqual(add(self.owner, name), 409)
        for name in ["", " ", "Jo ", "x" * 41, 10, None]:
            self.assertEqual(add(self.owner, name), 422)
        self.assertEqual(self.client.get("/group", headers=self.owner).json()["people"], ["A", "B", "Céline"])
        full = self.group | {"id": str(uuid4()), "people": ["A"] + [str(i) for i in range(49)]}
        owner = auth(self.client.post("/groups", headers=self.host, json=full).json()["token"])
        self.assertEqual(add(owner, "48"), 200)
        self.assertEqual(add(owner, "49"), 409)

    def test_simultaneous_members_and_expense(self):
        with ThreadPoolExecutor(4) as pool:
            additions = [pool.submit(self.client.post, "/members", headers=self.owner,
                                     json={"person": name}) for name in ["C", "D", "C"]]
            bill = self.send(self.owner)["entries"][0]
            self.assertEqual([task.result().status_code for task in additions], [200, 200, 200])
        saved = self.client.get("/group", headers=self.owner).json()
        self.assertEqual(saved["people"][:2], ["A", "B"])
        self.assertCountEqual(saved["people"][2:], ["C", "D"])
        self.assertEqual(saved["entries"], [bill])
