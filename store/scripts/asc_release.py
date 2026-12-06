#!/usr/bin/env python3
"""App Store Connect release helper (no browser).

  status                    show versions and builds
  metadata <ver>            push store text (store/listing.md) for en-US and ko: app name, subtitle, privacy policy URL,
                            description, keywords, promotional text, URLs, category, age rating, review notes
  prepare <ver> <build>     wait for the uploaded build, attach it to version <ver>
                            (and set What's New from store/release-notes/<ver>.md when the version is an update)
  screenshots <ver>         upload store/ios/iphone-6.9 and store/ios/ipad-13 to every localization
                            (sets that already hold screenshots are left alone)
  submit <ver>              create a review submission for the version and submit it

Upload the build first (docs/RELEASE.md). The API key stays in ~/.appstoreconnect (asc.py there signs the
requests); nothing from it is printed or committed.
"""
import hashlib, pathlib, re, sys, time, urllib.request

sys.path.insert(0, str(pathlib.Path.home() / ".appstoreconnect"))
import asc  # noqa: E402  (req(method, "/v1/...", body) -> dict)
import play_release  # noqa: E402  (listing.md parsing shared with the Play script)

APP_ID = "6843547733"
STORE = pathlib.Path(__file__).resolve().parents[1]
PRIVACY_URL = "https://github.com/ParkJeongseop/yeollin-hangul/blob/main/docs/PRIVACY.md"
WEBSITE = "https://github.com/ParkJeongseop/yeollin-hangul"
COPYRIGHT = "2026 Park Jeongseop"
SCREENSHOT_SETS = {"APP_IPHONE_67": "iphone-6.9", "APP_IPAD_PRO_3GEN_129": "ipad-13"}
AGE_RATING_FALSE = ["advertising", "gambling", "lootBox", "unrestrictedWebAccess", "userGeneratedContent",
                    "messagingAndChat", "parentalControls", "ageAssurance", "healthOrWellnessTopics",
                    "sharedLocation", "socialMedia", "datingAndRelationships"]
AGE_RATING_NONE = ["alcoholTobaccoOrDrugUseOrReferences", "contests", "gamblingSimulated", "gunsOrOtherWeapons",
                   "medicalOrTreatmentInformation", "profanityOrCrudeHumor", "sexualContentGraphicAndNudity",
                   "sexualContentOrNudity", "horrorOrFearThemes", "matureOrSuggestiveThemes",
                   "violenceCartoonOrFantasy", "violenceRealisticProlongedGraphicOrSadistic", "violenceRealistic"]


def api(method, path, body=None):
    return asc.req(method, "/v1" + path, body) or {}


def patch(kind, ident, attributes):
    return api("PATCH", f"/{kind}/{ident}", {"data": {"type": kind, "id": ident, "attributes": attributes}})


def listing_texts():
    """store/listing.md 에서 App Store 용 문구를 언어별로 읽는다."""
    text = (STORE / "listing.md").read_text()
    play = play_release.listing_texts()
    section = lambda heading: text.split(heading, 1)[1].split("\n### ", 1)[0].split("\n---", 1)[0]
    pick = lambda body, lang: re.search(rf"- {lang}: `(.+?)`", body).group(1)
    subtitle, promo = section("### App Store — Subtitle"), section("### App Store — Promotional Text")
    keywords = re.search(r"## 키워드.*?```\n(.*?)\n```", text, re.S).group(1).strip()
    notes = re.search(r"## 심사 노트.*?```\n(.*?)\n```", text, re.S).group(1).strip()
    out = {}
    for locale, play_lang, lang in (("en-US", "en-US", "EN"), ("ko", "ko-KR", "KO")):
        out[locale] = {"name": play[play_lang]["title"], "subtitle": pick(subtitle, lang),
                       "promotionalText": pick(promo, lang), "description": play[play_lang]["fullDescription"],
                       "keywords": keywords}
        assert len(out[locale]["name"]) <= 30 and len(out[locale]["subtitle"]) <= 30, locale
        assert len(out[locale]["promotionalText"]) <= 170 and len(keywords) <= 100, locale
    return out, notes


def version_of(ver):
    versions = api("GET", f"/apps/{APP_ID}/appStoreVersions?filter[platform]=IOS&limit=5")["data"]
    for v in versions:
        if v["attributes"]["versionString"] == ver:
            return v
    editable = [v for v in versions if v["attributes"]["appStoreState"] == "PREPARE_FOR_SUBMISSION"]
    if not editable:
        raise SystemExit(f"no version {ver} and no editable version to rename")
    print("renaming version", editable[0]["attributes"]["versionString"], "->", ver)
    return patch("appStoreVersions", editable[0]["id"], {"versionString": ver})["data"]


def status():
    for v in api("GET", f"/apps/{APP_ID}/appStoreVersions?limit=5")["data"]:
        a = v["attributes"]; print("version", a["versionString"], a["appStoreState"], v["id"])
    for b in api("GET", f"/builds?filter[app]={APP_ID}&sort=-uploadedDate&limit=5")["data"]:
        a = b["attributes"]; print("build", a["version"], a["processingState"], a.get("usesNonExemptEncryption"), b["id"])


def metadata(ver):
    texts, notes = listing_texts()
    version = version_of(ver)
    patch("appStoreVersions", version["id"], {"copyright": COPYRIGHT, "releaseType": "AFTER_APPROVAL"})
    patch("apps", APP_ID, {"contentRightsDeclaration": "DOES_NOT_USE_THIRD_PARTY_CONTENT"})

    info = api("GET", f"/apps/{APP_ID}/appInfos")["data"][0]
    api("PATCH", f"/appInfos/{info['id']}", {"data": {"type": "appInfos", "id": info["id"], "relationships": {
        "primaryCategory": {"data": {"type": "appCategories", "id": "PRODUCTIVITY"}}}}})
    patch("ageRatingDeclarations", info["id"], {**{k: False for k in AGE_RATING_FALSE}, **{k: "NONE" for k in AGE_RATING_NONE}})
    print("category PRODUCTIVITY, age rating answered (nothing applies)")

    info_locs = {l["attributes"]["locale"]: l for l in api("GET", f"/appInfos/{info['id']}/appInfoLocalizations")["data"]}
    ver_locs = {l["attributes"]["locale"]: l for l in api("GET", f"/appStoreVersions/{version['id']}/appStoreVersionLocalizations")["data"]}
    for locale, item in texts.items():
        info_attrs = {"name": item["name"], "subtitle": item["subtitle"], "privacyPolicyUrl": PRIVACY_URL}
        if locale in info_locs:
            patch("appInfoLocalizations", info_locs[locale]["id"], info_attrs)
        else:
            api("POST", "/appInfoLocalizations", {"data": {"type": "appInfoLocalizations", "attributes": {"locale": locale, **info_attrs},
                                                          "relationships": {"appInfo": {"data": {"type": "appInfos", "id": info["id"]}}}}})
        ver_attrs = {"description": item["description"], "keywords": item["keywords"], "promotionalText": item["promotionalText"],
                     "supportUrl": WEBSITE, "marketingUrl": WEBSITE}
        # 버전 현지화는 앱 정보 현지화를 만들 때 함께 생기므로 다시 읽는다.
        ver_locs = {l["attributes"]["locale"]: l for l in api("GET", f"/appStoreVersions/{version['id']}/appStoreVersionLocalizations")["data"]}
        if locale in ver_locs:
            patch("appStoreVersionLocalizations", ver_locs[locale]["id"], ver_attrs)
        else:
            api("POST", "/appStoreVersionLocalizations", {"data": {"type": "appStoreVersionLocalizations", "attributes": {"locale": locale, **ver_attrs},
                                                                   "relationships": {"appStoreVersion": {"data": {"type": "appStoreVersions", "id": version["id"]}}}}})
        print("text", locale, item["name"], "/", item["subtitle"])

    detail = api("GET", f"/appStoreVersions/{version['id']}/appStoreReviewDetail").get("data")
    if detail:
        patch("appStoreReviewDetails", detail["id"], {"notes": notes, "demoAccountRequired": False})
        print("review notes updated (contact kept)")
    else:
        print("review detail missing: create it with the contact (review_contact) before submitting")


def review_contact(ver, first, last, phone, email):
    texts, notes = listing_texts()
    version = version_of(ver)
    attrs = {"contactFirstName": first, "contactLastName": last, "contactPhone": phone, "contactEmail": email,
             "demoAccountRequired": False, "notes": notes}
    detail = api("GET", f"/appStoreVersions/{version['id']}/appStoreReviewDetail").get("data")
    if detail:
        patch("appStoreReviewDetails", detail["id"], attrs)
    else:
        api("POST", "/appStoreReviewDetails", {"data": {"type": "appStoreReviewDetails", "attributes": attrs,
                                                        "relationships": {"appStoreVersion": {"data": {"type": "appStoreVersions", "id": version["id"]}}}}})
    print("review contact and notes saved")


def prepare(ver, build_no):
    for _ in range(60):
        builds = api("GET", f"/builds?filter[app]={APP_ID}&filter[version]={build_no}&sort=-uploadedDate&limit=5")["data"]
        if builds and builds[0]["attributes"]["processingState"] == "VALID":
            build = builds[0]; break
        print("build", build_no, "not ready:", builds[0]["attributes"]["processingState"] if builds else "not uploaded yet", flush=True); time.sleep(60)
    else:
        raise SystemExit("build never became VALID")
    print("build", build_no, "usesNonExemptEncryption =", build["attributes"].get("usesNonExemptEncryption"), "(None: the encryption questionnaire is unanswered)")
    version = version_of(ver)
    api("PATCH", f"/appStoreVersions/{version['id']}/relationships/build", {"data": {"type": "builds", "id": build["id"]}})
    print("attached build", build_no, "to", ver)
    notes = {"ko": play_release.notes(ver)[0]["text"], "en-US": play_release.notes(ver)[1]["text"]}
    for loc in api("GET", f"/appStoreVersions/{version['id']}/appStoreVersionLocalizations")["data"]:
        try:
            patch("appStoreVersionLocalizations", loc["id"], {"whatsNew": notes[loc["attributes"]["locale"]]})
            print("whatsNew set for", loc["attributes"]["locale"])
        except Exception:
            print("whatsNew skipped for", loc["attributes"]["locale"], "(a first version has none)")


def upload_screenshot(set_id, path):
    data = pathlib.Path(path).read_bytes()
    asset = api("POST", "/appScreenshots", {"data": {"type": "appScreenshots", "attributes": {"fileName": pathlib.Path(path).name, "fileSize": len(data)},
                                                     "relationships": {"appScreenshotSet": {"data": {"type": "appScreenshotSets", "id": set_id}}}}})["data"]
    for op in asset["attributes"]["uploadOperations"]:
        req = urllib.request.Request(op["url"], method=op["method"], data=data[op["offset"]:op["offset"] + op["length"]],
                                     headers={h["name"]: h["value"] for h in op["requestHeaders"]})
        urllib.request.urlopen(req).read()
    patch("appScreenshots", asset["id"], {"uploaded": True, "sourceFileChecksum": hashlib.md5(data).hexdigest()})
    return asset["id"]


def screenshots(ver):
    version = version_of(ver)
    for loc in api("GET", f"/appStoreVersions/{version['id']}/appStoreVersionLocalizations")["data"]:
        locale = loc["attributes"]["locale"]
        for display_type, folder in SCREENSHOT_SETS.items():
            files = sorted((STORE / "ios" / folder).glob("*.png"))
            sets = api("GET", f"/appStoreVersionLocalizations/{loc['id']}/appScreenshotSets?filter[screenshotDisplayType]={display_type}")["data"]
            if sets and api("GET", f"/appScreenshotSets/{sets[0]['id']}/appScreenshots")["data"]:
                print(locale, display_type, "already has screenshots"); continue
            set_id = sets[0]["id"] if sets else api("POST", "/appScreenshotSets", {"data": {
                "type": "appScreenshotSets", "attributes": {"screenshotDisplayType": display_type},
                "relationships": {"appStoreVersionLocalization": {"data": {"type": "appStoreVersionLocalizations", "id": loc["id"]}}}}})["data"]["id"]
            ids = [upload_screenshot(set_id, f) for f in files]
            for _ in range(30):
                states = [api("GET", f"/appScreenshots/{i}")["data"]["attributes"]["assetDeliveryState"]["state"] for i in ids]
                if all(x == "COMPLETE" for x in states):
                    break
                if any(x == "FAILED" for x in states):
                    raise SystemExit(f"{locale} {display_type}: screenshot processing failed {states}")
                time.sleep(5)
            print(locale, display_type, [f.name for f in files], states, flush=True)


def submit(ver):
    version = version_of(ver)
    sub = api("POST", "/reviewSubmissions", {"data": {"type": "reviewSubmissions", "attributes": {"platform": "IOS"},
                                                      "relationships": {"app": {"data": {"type": "apps", "id": APP_ID}}}}})["data"]
    api("POST", "/reviewSubmissionItems", {"data": {"type": "reviewSubmissionItems", "relationships": {
        "reviewSubmission": {"data": {"type": "reviewSubmissions", "id": sub["id"]}},
        "appStoreVersion": {"data": {"type": "appStoreVersions", "id": version["id"]}}}}})
    patch("reviewSubmissions", sub["id"], {"submitted": True})
    print("submitted", ver, sub["id"])


if __name__ == "__main__":
    cmd = sys.argv[1:] or ["status"]
    {"status": status, "metadata": lambda: metadata(cmd[1]), "review_contact": lambda: review_contact(*cmd[1:6]),
     "prepare": lambda: prepare(cmd[1], cmd[2]), "screenshots": lambda: screenshots(cmd[1]), "submit": lambda: submit(cmd[1])}[cmd[0]]()
