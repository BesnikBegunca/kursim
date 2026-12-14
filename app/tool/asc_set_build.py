"""Attach the newest processed build to the App Store version being prepared."""
import os, sys, time
sys.path.insert(0, os.path.dirname(__file__))
from upload_screenshots import call  # same auth session

APP = os.environ["ASC_APP_ID"]
versions = call("GET", f"/apps/{APP}/appStoreVersions", params={"filter[platform]": "IOS"})["data"]
v = next(v for v in versions if v["attributes"]["appStoreState"] in {"PREPARE_FOR_SUBMISSION", "DEVELOPER_REJECTED", "REJECTED", "METADATA_REJECTED"})
for _ in range(30):
    builds = call("GET", "/builds", params={"filter[app]": APP, "sort": "-uploadedDate", "limit": 5})["data"]
    valid = [b for b in builds if b["attributes"]["processingState"] == "VALID"]
    print([(b["attributes"]["version"], b["attributes"]["processingState"]) for b in builds])
    if valid and valid[0]["id"] == builds[0]["id"]:
        break
    time.sleep(60)
b = valid[0]
call("PATCH", f"/appStoreVersions/{v['id']}/relationships/build", json={"data": {"type": "builds", "id": b["id"]}})
print("version", v["attributes"]["versionString"], "now uses build", b["attributes"]["version"])
