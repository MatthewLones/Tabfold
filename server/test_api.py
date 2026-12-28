import os
import secrets
import tempfile
import unittest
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
