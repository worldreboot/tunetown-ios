#!/usr/bin/env python3
"""Create the round-1 monetization products in App Store Connect.

Products (all for com.liglius.tunetown):
  com.liglius.tunetown.coins.300     consumable       $0.99   300 coins
  com.liglius.tunetown.coins.1100    consumable       $2.99   1,100 coins
  com.liglius.tunetown.coins.4000    consumable       $7.99   4,000 coins
  com.liglius.tunetown.coins.9000    consumable       $14.99  9,000 coins
  com.liglius.tunetown.starterpack   non-consumable   $1.99   1,000 coins, once per account
  com.liglius.tunetown.pro.annual    auto-renewing    $29.99/yr with a 1-week free trial (Pro Access group)

Coin amounts must match COIN_PRODUCTS in supabase/functions/redeem-coin-purchase (tune64 repo)
and CoinStoreService.coinsByProduct in the app.

Nothing is created unless you pass --apply, and --apply needs --only so products are created one
at a time. Re-running is safe: steps already done are skipped.

  python create_monetization_products.py                       # dry run: show the plan and what exists
  python create_monetization_products.py --apply --only com.liglius.tunetown.coins.300

Needs: pip install pyjwt cryptography requests
Env:   ASC_KEY_ID, ASC_ISSUER_ID, ASC_KEY_PATH (path to the AuthKey_XXXX.p8 file)

Still manual afterwards (Apple requires them before review):
  - a review screenshot for each product (App Store Connect > In-App Purchases / Subscriptions)
  - submitting each product with the next app version
"""
import argparse
import json
import os
import sys
import time

import jwt
import requests

API = "https://api.appstoreconnect.apple.com"
BUNDLE_ID = "com.liglius.tunetown"
PRO_GROUP_ID = "21842206"  # "Pro Access" subscription group

PRODUCTS = [
    {
        "product_id": "com.liglius.tunetown.coins.300",
        "kind": "CONSUMABLE",
        "reference_name": "Coins 300",
        "display_name": "300 Coins",
        "description": "300 coins to open artist crates.",
        "usd": "0.99",
    },
    {
        "product_id": "com.liglius.tunetown.coins.1100",
        "kind": "CONSUMABLE",
        "reference_name": "Coins 1100",
        "display_name": "1,100 Coins",
        "description": "1,100 coins to open artist crates.",
        "usd": "2.99",
    },
    {
        "product_id": "com.liglius.tunetown.coins.4000",
        "kind": "CONSUMABLE",
        "reference_name": "Coins 4000",
        "display_name": "4,000 Coins",
        "description": "4,000 coins to open artist crates.",
        "usd": "7.99",
    },
    {
        "product_id": "com.liglius.tunetown.coins.9000",
        "kind": "CONSUMABLE",
        "reference_name": "Coins 9000",
        "display_name": "9,000 Coins",
        "description": "9,000 coins to open artist crates.",
        "usd": "14.99",
    },
    {
        "product_id": "com.liglius.tunetown.starterpack",
        "kind": "NON_CONSUMABLE",
        "reference_name": "Starter Pack",
        "display_name": "Starter Pack",
        "description": "1,000 coins. A one-time offer for new players.",
        "usd": "1.99",
    },
    {
        "product_id": "com.liglius.tunetown.pro.annual",
        "kind": "SUBSCRIPTION",
        "reference_name": "Pro Annual",
        "display_name": "Pro Yearly",
        "description": "All Pro features, billed once a year.",
        "usd": "29.99",
        "period": "ONE_YEAR",
        "free_trial": "ONE_WEEK",
    },
]


# ---------------------------------------------------------------- API client

def token():
    with open(os.environ["ASC_KEY_PATH"]) as f:
        key = f.read()
    now = int(time.time())
    return jwt.encode(
        {"iss": os.environ["ASC_ISSUER_ID"], "iat": now, "exp": now + 900, "aud": "appstoreconnect-v1"},
        key,
        algorithm="ES256",
        headers={"kid": os.environ["ASC_KEY_ID"], "typ": "JWT"},
    )


def request(method, path, body=None):
    # Apple's API sometimes returns a one-off 5xx or rate limit; retry those with a backoff.
    for attempt in range(5):
        r = requests.request(
            method,
            API + path,
            headers={"Authorization": f"Bearer {token()}", "Content-Type": "application/json"},
            data=json.dumps(body) if body is not None else None,
            timeout=60,
        )
        if r.status_code < 500 and r.status_code != 429:
            break
        time.sleep(2 * (attempt + 1))
    if r.status_code >= 400:
        raise SystemExit(f"{method} {path} -> {r.status_code}: {r.text[:1500]}")
    return r.json() if r.text else {}


def get_all(path):
    out, nxt = [], path
    while nxt:
        d = request("GET", nxt)
        out.extend(d.get("data", []))
        link = d.get("links", {}).get("next")
        nxt = link.replace(API, "") if link else None
    return out


def rel(type_, id_):
    return {"data": {"type": type_, "id": id_}}


# ---------------------------------------------------------------- lookups

def app_id():
    apps = request("GET", f"/v1/apps?filter[bundleId]={BUNDLE_ID}")["data"]
    if not apps:
        raise SystemExit(f"No app with bundle id {BUNDLE_ID}")
    return apps[0]["id"]


def all_territories():
    return [t["id"] for t in get_all("/v1/territories?limit=200")]


def find_iap(aid, product_id):
    for iap in get_all(f"/v1/apps/{aid}/inAppPurchasesV2?limit=200"):
        if iap["attributes"].get("productId") == product_id:
            return iap
    return None


def find_subscription(product_id):
    for s in get_all(f"/v1/subscriptionGroups/{PRO_GROUP_ID}/subscriptions?limit=50"):
        if s["attributes"].get("productId") == product_id:
            return s
    return None


def find_price_point(path, usd):
    for pp in get_all(path):
        if pp["attributes"].get("customerPrice") == usd:
            return pp
    raise SystemExit(f"No USD price point of {usd} at {path}")


# ---------------------------------------------------------------- one-time purchases

def create_iap(aid, p, territories):
    iap = find_iap(aid, p["product_id"])
    if iap:
        print(f"  exists: {iap['id']} ({iap['attributes'].get('state')})")
    else:
        iap = request("POST", "/v2/inAppPurchases", {"data": {
            "type": "inAppPurchases",
            "attributes": {
                "name": p["reference_name"],
                "productId": p["product_id"],
                "inAppPurchaseType": p["kind"],
                "familySharable": False,
                "reviewNote": "Coins are spent in-game to open artist crates. Use any account; coins appear in the header after purchase.",
            },
            "relationships": {"app": rel("apps", aid)},
        }})["data"]
        print(f"  created product {iap['id']}")
    iid = iap["id"]

    locs = get_all(f"/v2/inAppPurchases/{iid}/inAppPurchaseLocalizations?limit=50")
    if any(l["attributes"].get("locale") == "en-US" for l in locs):
        print("  en-US localization exists")
    else:
        request("POST", "/v1/inAppPurchaseLocalizations", {"data": {
            "type": "inAppPurchaseLocalizations",
            "attributes": {"locale": "en-US", "name": p["display_name"], "description": p["description"]},
            "relationships": {"inAppPurchaseV2": rel("inAppPurchases", iid)},
        }})
        print("  added en-US name and description")

    try:
        existing = request("GET", f"/v2/inAppPurchases/{iid}/iapPriceSchedule?include=manualPrices")
    except SystemExit:
        existing = {}  # 404 until a price schedule is created
    if existing.get("data") and existing["data"].get("relationships", {}).get("manualPrices", {}).get("data"):
        print("  price already set")
    else:
        pp = find_price_point(f"/v2/inAppPurchases/{iid}/pricePoints?filter[territory]=USA&limit=200", p["usd"])
        request("POST", "/v1/inAppPurchasePriceSchedules", {
            "data": {
                "type": "inAppPurchasePriceSchedules",
                "relationships": {
                    "inAppPurchase": rel("inAppPurchases", iid),
                    "baseTerritory": rel("territories", "USA"),
                    "manualPrices": {"data": [{"type": "inAppPurchasePrices", "id": "${price}"}]},
                },
            },
            "included": [{
                "type": "inAppPurchasePrices",
                "id": "${price}",
                "attributes": {"startDate": None},
                "relationships": {"inAppPurchasePricePoint": rel("inAppPurchasePricePoints", pp["id"])},
            }],
        })
        print(f"  set price ${p['usd']} (other countries follow Apple's equalized prices)")

    try:
        avail = request("GET", f"/v2/inAppPurchases/{iid}/inAppPurchaseAvailability")
    except SystemExit:
        avail = {}
    if avail.get("data"):
        print("  availability already set")
    else:
        request("POST", "/v1/inAppPurchaseAvailabilities", {"data": {
            "type": "inAppPurchaseAvailabilities",
            "attributes": {"availableInNewTerritories": True},
            "relationships": {
                "inAppPurchase": rel("inAppPurchases", iid),
                "availableTerritories": {"data": [{"type": "territories", "id": t} for t in territories]},
            },
        }})
        print(f"  made available in {len(territories)} territories")


# ---------------------------------------------------------------- subscription

def create_subscription(p, territories):
    sub = find_subscription(p["product_id"])
    if sub:
        print(f"  exists: {sub['id']} ({sub['attributes'].get('state')})")
    else:
        sub = request("POST", "/v1/subscriptions", {"data": {
            "type": "subscriptions",
            "attributes": {
                "name": p["reference_name"],
                "productId": p["product_id"],
                "subscriptionPeriod": p["period"],
                "familySharable": False,
                "reviewNote": "Yearly option of Tune64 Pro, same benefits as the monthly plan.",
            },
            "relationships": {"group": rel("subscriptionGroups", PRO_GROUP_ID)},
        }})["data"]
        print(f"  created subscription {sub['id']}")
    sid = sub["id"]

    locs = get_all(f"/v1/subscriptions/{sid}/subscriptionLocalizations?limit=50")
    if any(l["attributes"].get("locale") == "en-US" for l in locs):
        print("  en-US localization exists")
    else:
        request("POST", "/v1/subscriptionLocalizations", {"data": {
            "type": "subscriptionLocalizations",
            "attributes": {"locale": "en-US", "name": p["display_name"], "description": p["description"]},
            "relationships": {"subscription": rel("subscriptions", sid)},
        }})
        print("  added en-US name and description")

    try:
        avail = request("GET", f"/v1/subscriptions/{sid}/subscriptionAvailability")
    except SystemExit:
        avail = {}
    if avail.get("data"):
        print("  availability already set")
    else:
        request("POST", "/v1/subscriptionAvailabilities", {"data": {
            "type": "subscriptionAvailabilities",
            "attributes": {"availableInNewTerritories": True},
            "relationships": {
                "subscription": rel("subscriptions", sid),
                "availableTerritories": {"data": [{"type": "territories", "id": t} for t in territories]},
            },
        }})
        print(f"  made available in {len(territories)} territories")

    # Subscriptions need a price per territory. Use the USD price point plus Apple's equalized
    # price points for every other territory.
    priced = {
        pr["relationships"]["territory"]["data"]["id"]
        for pr in get_all(f"/v1/subscriptions/{sid}/prices?include=territory&limit=200")
        if pr.get("relationships", {}).get("territory", {}).get("data")
    }
    usd_pp = find_price_point(f"/v1/subscriptions/{sid}/pricePoints?filter[territory]=USA&limit=200", p["usd"])
    points = {"USA": usd_pp["id"]}
    for eq in get_all(f"/v1/subscriptionPricePoints/{usd_pp['id']}/equalizations?include=territory&limit=200"):
        t = eq.get("relationships", {}).get("territory", {}).get("data", {}).get("id")
        if t:
            points[t] = eq["id"]
    todo = [t for t in territories if t in points and t not in priced]
    for i, t in enumerate(todo, 1):
        request("POST", "/v1/subscriptionPrices", {"data": {
            "type": "subscriptionPrices",
            "attributes": {"startDate": None, "preserveCurrentPrice": False},
            "relationships": {
                "subscription": rel("subscriptions", sid),
                "subscriptionPricePoint": rel("subscriptionPricePoints", points[t]),
                "territory": rel("territories", t),
            },
        }})
        if i % 25 == 0:
            print(f"    priced {i}/{len(todo)} territories")
    print(f"  prices: {len(priced)} already set, {len(todo)} added (${p['usd']} in the US)")

    if p.get("free_trial"):
        offers = get_all(f"/v1/subscriptions/{sid}/introductoryOffers?include=territory&limit=200")
        has_offer = {
            o["relationships"]["territory"]["data"]["id"]
            for o in offers
            if o.get("relationships", {}).get("territory", {}).get("data")
        }
        todo = [t for t in territories if t not in has_offer]
        for t in todo:
            request("POST", "/v1/subscriptionIntroductoryOffers", {"data": {
                "type": "subscriptionIntroductoryOffers",
                "attributes": {
                    "duration": p["free_trial"],
                    "offerMode": "FREE_TRIAL",
                    "numberOfPeriods": 1,
                    "startDate": None,
                    "endDate": None,
                },
                "relationships": {
                    "subscription": rel("subscriptions", sid),
                    "territory": rel("territories", t),
                },
            }})
        print(f"  free trial ({p['free_trial']}): {len(has_offer)} territories already had it, {len(todo)} added")


# ---------------------------------------------------------------- main

def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--apply", action="store_true", help="actually create (default is a dry run)")
    ap.add_argument("--only", help="product id to create; required with --apply")
    args = ap.parse_args()

    if args.apply and not args.only:
        raise SystemExit("--apply needs --only <product id>, so products are created one at a time")
    selected = [p for p in PRODUCTS if not args.only or p["product_id"] == args.only]
    if not selected:
        raise SystemExit(f"Unknown product id {args.only}")

    aid = app_id()
    print(f"App {BUNDLE_ID} ({aid})")

    if not args.apply:
        print("\nDry run. Nothing will be created.\n")
        for p in selected:
            if p["kind"] == "SUBSCRIPTION":
                found = find_subscription(p["product_id"])
            else:
                found = find_iap(aid, p["product_id"])
            status = f"EXISTS ({found['attributes'].get('state')})" if found else "to create"
            extra = f", {p['period']}, free trial {p['free_trial']}" if p["kind"] == "SUBSCRIPTION" else ""
            print(f"  {p['product_id']:38} {p['kind']:15} ${p['usd']:>6}{extra}  -> {status}")
            print(f"      \"{p['display_name']}\": {p['description']}")
        print("\nTo create one: --apply --only <product id>")
        return

    territories = all_territories()
    for p in selected:
        print(f"\n{p['product_id']} ({p['kind']}, ${p['usd']})")
        if p["kind"] == "SUBSCRIPTION":
            create_subscription(p, territories)
        else:
            create_iap(aid, p, territories)
    print("\nDone. Add a review screenshot for each new product in App Store Connect before submitting.")


if __name__ == "__main__":
    sys.exit(main())
