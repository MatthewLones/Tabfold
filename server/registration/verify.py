"""Smoke-test a dedicated registration deployment with synthetic IDs only."""
import json
import pathlib
import plistlib
import secrets
import sys

import httpx

settings = json.loads(pathlib.Path(sys.argv[1]).read_text())
origin = settings["ORIGIN"]
invite = "/i/" + settings["INVITE"]
owner = settings["OWNER"]
client = httpx.Client(base_url=origin, timeout=15, follow_redirects=False)
manual = secrets.token_hex(20).upper()
phone = "00008030-" + secrets.token_hex(8).upper()


def entries(remove=""):
    response = client.post("/owner", data={"access": owner, "format": "json", "remove": remove})
    assert response.status_code == 200, response.status_code
    return {row["udid"]: row for row in response.json()}


def verify():
    for route in ("/", "/i/bad", "/owner", "/group", "/devices"):
        assert client.get(route).status_code == 404
    assert client.post("/owner", data={"access": settings["INVITE"]}).status_code == 404
    assert client.post(invite, data={"method": "manual", "name": "Sample", "udid": "123"}).status_code == 400
    assert client.post(invite, data={"method": "manual", "name": "<bad>", "udid": manual}).status_code == 400
    data = {"method": "profile", "name": "Test registration"}
    response = client.post(invite, data=data)
    assert response.headers["content-type"] == "application/x-apple-aspen-config"
    assert "no-store" in response.headers["cache-control"]
    config = plistlib.loads(response.content)
    assert config["PayloadType"] == "Profile Service"
    assert settings["HOST_NAME"] in config["PayloadDescription"]
    payload = config["PayloadContent"]
    assert payload["DeviceAttributes"] == ["UDID"]
    assert set(payload) == {"Challenge", "URL", "DeviceAttributes"}
    callback = payload["URL"]
    assert callback == origin + "/submit/" + payload["Challenge"]
    def submit(value):
        xml = plistlib.dumps({"UDID": phone, "CHALLENGE": value})
        return client.post(callback, content=b"\x30\x82\xff" + xml + b"\x00\xff",
                           headers={"Content-Type": "application/pkcs7-signature"})
    assert submit("abc").status_code == 400
    res = submit(payload["Challenge"])
    assert res.status_code == 301, res.status_code
    assert "Device ID received" in client.get(res.headers["Location"]).text
    assert submit(payload["Challenge"]).status_code == 400
    if origin.startswith("https:"):
        assert "Device ID received" in client.get("/status").text
    assert entries()[phone]["name"] == data["name"]
    for name in ["Sample", "Another"]:
        response = client.post(invite, data={"method": "manual", "name": name, "udid": manual.lower()})
        assert response.status_code == 200
    assert entries()[manual]["name"] == "Sample"
    report = client.post("/owner", data={"access": owner})
    assert manual in report.text and phone in report.text
    assert "no-store" in report.headers["cache-control"]
    for route in (invite, "/status", "/thanks"):
        page = client.get(route)
        assert page.status_code == 200 and manual not in page.text and phone not in page.text
        assert owner not in page.text and "no-store" in page.headers["cache-control"]


page = client.get(invite)
assert page.status_code == 200 and "Register your iPhone" in page.text, page.status_code
assert owner not in page.text and manual not in entries() and phone not in entries()
try:
    verify()
finally:
    assert manual not in entries(manual)
    assert phone not in entries(phone)
print("Passed invite, profile format, simulated iOS reply, manual entry, owner access, replay, duplicate and cleanup checks.")
