"""Microsoft Planetary Computer: STAC search and signed blob URLs (no account, no key).

Its blobs answer HTTP 409 without a shared access signature; the anonymous token service hands one
out per collection (GET <SAS>/<collection> -> {"token", "msft:expiry"}), appended to an asset's href
as its query string. A token is fetched when it is first needed and again 10 minutes before it
expires. It lives only in this process and in the environment of the subprocesses it starts
(PC_TOKEN_<collection>): never write one to a file, a log or the console; scrub() takes it out of
error text before that is printed.
"""
import calendar
import http.client
import json
import os
import time
import urllib.request

STAC = "https://planetarycomputer.microsoft.com/api/stac/v1"
SAS = "https://planetarycomputer.microsoft.com/api/sas/v1/token"
REFRESH_S = 600
_tokens = {}      # collection -> (token, expiry as unix seconds)


def _env_key(collection):
    return "PC_TOKEN_" + collection.replace("-", "_").upper()


def _get_json(url, body=None, tries=5):
    req = urllib.request.Request(url, data=None if body is None else json.dumps(body).encode(),
                                 headers={"Content-Type": "application/json",
                                          "User-Agent": "skiattle-pipeline (lidar for a ski game)"})
    for attempt in range(tries):
        try:
            with urllib.request.urlopen(req, timeout=60) as res:
                return json.loads(res.read())
        except (OSError, http.client.HTTPException):
            if attempt == tries - 1:
                raise
            time.sleep(2 + 3 * attempt)


def token(collection):
    """A SAS token for the collection's blobs, refreshed when under REFRESH_S from expiry. A token handed
    down in the environment by the parent process is used as it is (the parent keeps it fresh)."""
    env = os.environ.get(_env_key(collection))
    if env:
        return env
    tok, exp = _tokens.get(collection, (None, 0))
    if time.time() > exp - REFRESH_S:
        d = _get_json(f"{SAS}/{collection}")
        exp = calendar.timegm(time.strptime(d["msft:expiry"][:19], "%Y-%m-%dT%H:%M:%S"))
        tok = d["token"]
        _tokens[collection] = (tok, exp)
    return tok


def env(collection):
    """os.environ plus a fresh token for subprocesses that read the collection's blobs."""
    return {**os.environ, _env_key(collection): token(collection)}


def sign(href, collection):
    return f"{href}?{token(collection)}"


def scrub(text):
    """Error text with any token this process holds or was handed taken out."""
    for tok in [t for t, _ in _tokens.values()] + [v for k, v in os.environ.items() if k.startswith("PC_TOKEN_")]:
        text = text.replace(tok, "<sas>")
    return text


def search(collection, bbox, **extra):
    """Every STAC item of the collection whose footprint meets bbox (lon/lat), following the pages."""
    items, body = [], {"collections": [collection], "bbox": list(bbox), "limit": 250, **extra}
    url = f"{STAC}/search"
    while url:
        d = _get_json(url, body)
        items += d["features"]
        nxt = [link for link in d.get("links", []) if link.get("rel") == "next"]
        url, body = (nxt[0]["href"], nxt[0].get("body", body)) if nxt else (None, None)
    return items
