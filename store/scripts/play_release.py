#!/usr/bin/env python3
"""Google Play release helper (no browser).

  check                       create and discard an edit (verifies the service account can reach the app)
  listing                     push store text (store/listing.md) and images (store/android) for en-US and ko-KR,
                              then commit — store listing changes go to review with the next release
  upload <aab> <ver> <track> [status]
                              create an edit, upload the bundle, stage it on <track> (internal/production) with
                              release notes from store/release-notes/<ver>.md (the edit is NOT committed).
                              status defaults to "completed"; an app that has never been published only
                              accepts "draft" (roll the draft out in Play Console)
  commit <edit id>            commit a staged edit (publishes to the staged track)
  discard <edit id>           throw a staged edit away

Service account: ~/.playconsole/play-publisher.json (never printed or committed).
"""
import json, re, sys, time, urllib.request, urllib.error, pathlib
import jwt

PKG = "com.parkjeongseop.hwp"
BASE = f"https://androidpublisher.googleapis.com/androidpublisher/v3/applications/{PKG}"
UPLOAD = f"https://androidpublisher.googleapis.com/upload/androidpublisher/v3/applications/{PKG}"
STORE = pathlib.Path(__file__).resolve().parents[1]
NOTES = STORE / "release-notes"
CONTACT_EMAIL = "parkjeongseop+hwp@parkjeongseop.com"
WEBSITE = "https://github.com/ParkJeongseop/yeollin-hangul"

_token = None


def token():
    global _token
    if _token and _token[1] > time.time() + 60:
        return _token[0]
    sa = json.loads((pathlib.Path.home() / ".playconsole/play-publisher.json").read_text())
    now = int(time.time())
    assertion = jwt.encode({"iss": sa["client_email"], "scope": "https://www.googleapis.com/auth/androidpublisher",
                            "aud": "https://oauth2.googleapis.com/token", "iat": now, "exp": now + 3600}, sa["private_key"], algorithm="RS256")
    data = f"grant_type=urn%3Aietf%3Aparams%3Aoauth%3Agrant-type%3Ajwt-bearer&assertion={assertion}".encode()
    with urllib.request.urlopen(urllib.request.Request("https://oauth2.googleapis.com/token", data=data)) as r:
        _token = (json.loads(r.read())["access_token"], now + 3600)
    return _token[0]


def api(method, url, body=None, raw=None, ctype="application/json"):
    req = urllib.request.Request(url, method=method, headers={"Authorization": f"Bearer {token()}", "Content-Type": ctype},
                                 data=raw if raw is not None else (json.dumps(body).encode() if body is not None else None))
    try:
        with urllib.request.urlopen(req) as r:
            return json.loads(r.read() or b"{}")
    except urllib.error.HTTPError as e:
        raise SystemExit(f"{method} {url} -> {e.code}: {e.read().decode()[:800]}")


def notes(ver):
    text = (NOTES / f"{ver}.md").read_text()
    ko = text.split("## 한국어", 1)[1].split("\n## ", 1)[0].strip().split("\n", 1)[1].strip()
    en = text.split("## English", 1)[1].strip()
    return [{"language": "ko-KR", "text": ko[:500]}, {"language": "en-US", "text": en[:500]}]


def listing_texts():
    """store/listing.md 에서 언어별 제목·간단한 설명·전체 설명을 읽는다."""
    text = (STORE / "listing.md").read_text()
    title_row = re.search(r"\| 앱 이름 \([^|]*\) \| \*\*(.+?)\*\* \(en[^)]*\) / \*\*(.+?)\*\* \(ko\) \|", text)
    short = text.split("### Play Store — 간단한 설명", 1)[1].split("---", 1)[0]
    full = text.split("## 전체 설명", 1)[1].split("\n---", 1)[0]
    block = lambda heading: re.search(rf"### {heading}\s+```\n(.*?)\n```", full, re.S).group(1).strip()
    pick = lambda lang: re.search(rf"- {lang}: `(.+?)`", short).group(1)
    return {
        "en-US": {"title": title_row.group(1), "shortDescription": pick("EN"), "fullDescription": block("English")},
        "ko-KR": {"title": title_row.group(2), "shortDescription": pick("KO"), "fullDescription": block("한국어")},
    }


def listing():
    texts = listing_texts()
    for lang, item in texts.items():
        assert len(item["title"]) <= 30 and len(item["shortDescription"]) <= 80 and len(item["fullDescription"]) <= 4000, lang
    edit = api("POST", f"{BASE}/edits", {})["id"]
    print("edit", edit)
    api("PUT", f"{BASE}/edits/{edit}/details", {"defaultLanguage": "en-US", "contactEmail": CONTACT_EMAIL, "contactWebsite": WEBSITE})
    images = STORE / "android"
    shots = sorted(p for p in images.glob("0*.png"))
    for lang, item in texts.items():
        api("PUT", f"{BASE}/edits/{edit}/listings/{lang}", {"language": lang, **item})
        for kind, files in (("icon", [images / "icon_512.png"]), ("featureGraphic", [images / "feature_graphic.png"]), ("phoneScreenshots", shots)):
            api("DELETE", f"{BASE}/edits/{edit}/listings/{lang}/{kind}")
            for file in files:
                api("POST", f"{UPLOAD}/edits/{edit}/listings/{lang}/{kind}?uploadType=media", raw=file.read_bytes(), ctype="image/png")
        print("listing", lang, item["title"], f"({len(shots)} screenshots)")
    print(api("POST", f"{BASE}/edits/{edit}:commit", {}))


def upload(aab, ver, track, status="completed"):
    edit = api("POST", f"{BASE}/edits", {})["id"]
    print("edit", edit)
    bundle = api("POST", f"{UPLOAD}/edits/{edit}/bundles?uploadType=media", raw=pathlib.Path(aab).read_bytes(), ctype="application/octet-stream")
    print("uploaded versionCode", bundle["versionCode"])
    api("PUT", f"{BASE}/edits/{edit}/tracks/{track}",
        {"track": track, "releases": [{"name": ver, "versionCodes": [str(bundle["versionCode"])], "status": status, "releaseNotes": notes(ver)}]})
    print(f"staged on {track} as {status} (not committed). commit with:", f"play_release.py commit {edit}")


def check():
    edit = api("POST", f"{BASE}/edits", {})["id"]
    api("DELETE", f"{BASE}/edits/{edit}")
    print("ok: the service account can edit", PKG)


def commit(edit):
    print(api("POST", f"{BASE}/edits/{edit}" + ":commit", {}))


def discard(edit):
    api("DELETE", f"{BASE}/edits/{edit}"); print("discarded", edit)


if __name__ == "__main__":
    cmd = sys.argv[1:]
    {"check": check, "listing": listing, "upload": lambda: upload(*cmd[1:5]),
     "commit": lambda: commit(cmd[1]), "discard": lambda: discard(cmd[1])}[cmd[0]]()
