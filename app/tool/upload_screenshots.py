"""Upload ./screenshots/*.png to the App Store version being prepared (every localization).

Env: ASC_KEY_ID, ASC_ISSUER_ID, ASC_PRIVATE_KEY, ASC_APP_ID. Replaces the screenshots in the set.
"""
import glob
import hashlib
import os
import sys
import time

import jwt
import requests
from PIL import Image

API = "https://api.appstoreconnect.apple.com/v1"


def token():
    now = int(time.time())
    return jwt.encode(
        {"iss": os.environ["ASC_ISSUER_ID"], "iat": now, "exp": now + 1100, "aud": "appstoreconnect-v1"},
        os.environ["ASC_PRIVATE_KEY"],
        algorithm="ES256",
        headers={"kid": os.environ["ASC_KEY_ID"], "typ": "JWT"},
    )


S = requests.Session()
S.headers["Authorization"] = f"Bearer {token()}"


def call(method, path, **kw):
    r = S.request(method, path if path.startswith("http") else API + path, timeout=60, **kw)
    if r.status_code >= 400:
        print(method, path, r.status_code, r.text[:800])
        r.raise_for_status()
    return r.json() if r.content else {}


def display_type(w, h):
    w, h = min(w, h), max(w, h)
    if (w, h) in {(1320, 2868), (1290, 2796), (1260, 2736)}:
        return "APP_IPHONE_67"
    if (w, h) in {(1242, 2688), (1284, 2778)}:
        return "APP_IPHONE_65"
    if (w, h) in {(1206, 2622), (1179, 2556)}:
        return "APP_IPHONE_61"
    sys.exit(f"unsupported screenshot size {w}x{h}")


def main():
    files = sorted(glob.glob("screenshots/*.png"))
    if not files:
        sys.exit("no screenshots")
    dtype = display_type(*Image.open(files[0]).size)
    app = os.environ["ASC_APP_ID"]
    versions = call("GET", f"/apps/{app}/appStoreVersions", params={"filter[platform]": "IOS", "limit": 10})["data"]
    editable = [v for v in versions if v["attributes"]["appStoreState"] in
                {"PREPARE_FOR_SUBMISSION", "DEVELOPER_REJECTED", "REJECTED", "METADATA_REJECTED"}]
    if not editable:
        sys.exit("no editable App Store version")
    version = editable[0]
    print("version", version["attributes"]["versionString"], dtype)
    locs = call("GET", f"/appStoreVersions/{version['id']}/appStoreVersionLocalizations")["data"]
    for loc in locs:
        sets = call("GET", f"/appStoreVersionLocalizations/{loc['id']}/appScreenshotSets")["data"]
        sset = next((s for s in sets if s["attributes"]["screenshotDisplayType"] == dtype), None)
        if sset is None:
            sset = call("POST", "/appScreenshotSets", json={"data": {
                "type": "appScreenshotSets",
                "attributes": {"screenshotDisplayType": dtype},
                "relationships": {"appStoreVersionLocalization": {
                    "data": {"type": "appStoreVersionLocalizations", "id": loc["id"]}}}}})["data"]
        for old in call("GET", f"/appScreenshotSets/{sset['id']}/appScreenshots")["data"]:
            call("DELETE", f"/appScreenshots/{old['id']}")
        for f in files:
            data = open(f, "rb").read()
            shot = call("POST", "/appScreenshots", json={"data": {
                "type": "appScreenshots",
                "attributes": {"fileName": os.path.basename(f), "fileSize": len(data)},
                "relationships": {"appScreenshotSet": {"data": {"type": "appScreenshotSets", "id": sset["id"]}}}}})["data"]
            for op in shot["attributes"]["uploadOperations"]:
                chunk = data[op["offset"]: op["offset"] + op["length"]]
                headers = {h["name"]: h["value"] for h in op.get("requestHeaders", [])}
                requests.request(op["method"], op["url"], data=chunk, headers=headers, timeout=120).raise_for_status()
            call("PATCH", f"/appScreenshots/{shot['id']}", json={"data": {
                "type": "appScreenshots", "id": shot["id"],
                "attributes": {"uploaded": True, "sourceFileChecksum": hashlib.md5(data).hexdigest()}}})
            print(loc["attributes"]["locale"], "uploaded", f)


if __name__ == "__main__":
    main()
