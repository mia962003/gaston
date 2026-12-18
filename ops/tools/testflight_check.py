"""Prints the latest builds in App Store Connect: processing state, TestFlight state, groups."""
import json, os, time, urllib.request
import jwt

key = os.environ["ASC_KEY_P8"]
token = jwt.encode({"iss": os.environ["ASC_ISSUER_ID"], "iat": int(time.time()), "exp": int(time.time()) + 600,
                    "aud": "appstoreconnect-v1"}, key, algorithm="ES256", headers={"kid": os.environ["ASC_KEY_ID"]})

def get(path):
    req = urllib.request.Request("https://api.appstoreconnect.apple.com" + path, headers={"Authorization": f"Bearer {token}"})
    return json.load(urllib.request.urlopen(req))

app = get("/v1/apps?filter[bundleId]=com.miapellegrini.gaston")["data"][0]
print("app", app["id"], app["attributes"]["name"])
builds = get(f"/v1/builds?filter[app]={app['id']}&sort=-uploadedDate&limit=6&include=buildBetaDetail")
details = {d["id"]: d["attributes"] for d in builds.get("included", []) if d["type"] == "buildBetaDetails"}
for b in builds["data"]:
    a = b["attributes"]
    det = details.get(b["relationships"]["buildBetaDetail"]["data"]["id"], {})
    groups = [g["attributes"]["name"] for g in get(f"/v1/builds/{b['id']}/betaGroups")["data"]]
    print(f"build {a['version']}: uploaded {a['uploadedDate']} processing={a['processingState']} expired={a['expired']} "
          f"internal={det.get('internalBuildState')} external={det.get('externalBuildState')} groups={groups}")
for g in get(f"/v1/apps/{app['id']}/betaGroups")["data"]:
    ga = g["attributes"]
    testers = get(f"/v1/betaGroups/{g['id']}/betaTesters")["data"]
    print("group", ga["name"], "internal" if ga.get("isInternalGroup") else "external",
          "auto-distribution" if ga.get("hasAccessToAllBuilds") else "manual", "testers:", len(testers))
