from __future__ import annotations

import json
import logging
import re
import time
import unicodedata
from dataclasses import dataclass, field
from datetime import datetime
from typing import Any, Iterator

from ..config import settings

log = logging.getLogger("kursim.scrapers")

try:  # curl_cffi speaks like a real Chrome (TLS + HTTP/2), which store CDNs expect
    from curl_cffi import requests as _http

    _IMPERSONATE = {"impersonate": "chrome"}
except ImportError:  # pragma: no cover - fallback for local dev without curl_cffi
    import httpx as _http  # type: ignore

    _IMPERSONATE = {}

CHROME_UA = (
    "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 "
    "(KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36"
)

# Normalised categories used for matching across stores (order matters: first match wins).
CATEGORY_WORDS = [
    ("tee", ["t-shirt", "tshirt", "t shirt", "tee"]),
    ("sweatshirt", ["sweatshirt", "hoodie", "hooded sweat"]),
    ("jacket", ["jacket", "puffer", "bomber", "blazer", "parka", "gilet", "anorak", "overshirt", "waistcoat", "vest"]),
    ("coat", ["coat", "trench", "cape"]),
    ("jeans", ["jean", "denim"]),
    ("pants", ["trouser", "pant", "jogger", "chino", "legging", "cargo", "culotte"]),
    ("shorts", ["short", "bermuda"]),
    ("knit", ["knit", "sweater", "jumper", "cardigan", "pullover", "polo neck", "turtleneck"]),
    ("shirt", ["shirt", "blouse"]),
    ("dress", ["dress", "jumpsuit", "playsuit"]),
    ("skirt", ["skirt", "skort"]),
    ("top", ["top", "bodysuit", "body ", "camisole", "corset"]),
    ("shoes", ["sneaker", "trainer", "shoe", "boot", "sandal", "loafer", "heel", "mule", "ballet flat", "clog", "slipper"]),
    ("bag", ["bag", "tote", "backpack", "clutch", "purse", "wallet"]),
    ("accessory", ["belt", "scarf", "hat", "cap", "beanie", "glove", "sunglasses", "earring", "necklace",
                   "bracelet", "ring", "hair", "sock", "tie", "jewel"]),
    ("underwear", ["bra", "brief", "knicker", "boxer", "pyjama", "pajama", "lingerie", "bikini", "swimsuit"]),
    ("beauty", ["perfume", "eau de", "fragrance", "lipstick", "nail", "cologne", "edt", "edp"]),
]


def guess_category(*texts: str | None) -> str | None:
    blob = " ".join(t.lower() for t in texts if t)
    for cat, words in CATEGORY_WORDS:
        # word must start at a word boundary ("sweatshirt" is not a "t-shirt")
        if any(re.search(r"(?<![a-z])" + re.escape(w.strip()), blob) for w in words):
            return cat
    return None


def guess_gender(*texts: str | None) -> str | None:
    blob = " ".join(t.lower() for t in texts if t)
    if re.search(r"\b(kid|kids|girl|boy|baby|niñ|child|teen)", blob):
        return "kids"
    if re.search(r"\b(woman|women|she|mujer|ladies|female)\b", blob):
        return "women"
    if re.search(r"\b(man|men|he|hombre|male)\b", blob):
        return "men"
    return None


def slugify(text: str) -> str:
    t = unicodedata.normalize("NFKD", text.lower())
    t = "".join(c for c in t if not unicodedata.combining(c))
    return re.sub(r"[^a-z0-9]+", "-", t).strip("-") or "product"


def cents(v: Any) -> float | None:
    if v in (None, "", 0, "0"):
        return None
    try:
        return round(int(v) / 100, 2)
    except (TypeError, ValueError):
        return None


@dataclass
class ScrapedProduct:
    external_id: str
    name: str
    url: str
    price: float
    original_price: float | None = None
    currency: str = "EUR"
    image_url: str | None = None
    color: str | None = None
    composition: str | None = None
    gender: str | None = None
    category: str | None = None
    sizes_in_stock: list[str] | None = None
    images: list[str] | None = None
    # Only the demo scraper fills this (backfilled history for testing).
    history: list[tuple[datetime, float, float | None]] = field(default_factory=list)


class BaseScraper:
    """Subclass and implement `scrape()`. One instance per store config entry."""

    def __init__(self, store_slug: str, options: dict):
        self.store_slug = store_slug
        self.options = options
        self.delay = float(options.get("delay", settings.request_delay_seconds))
        self._last_request = 0.0
        self.requests = 0
        self.errors = 0
        headers = {
            "User-Agent": CHROME_UA,
            "Accept": "application/json, text/plain, */*",
            "Accept-Language": options.get("accept_language", "en-GB,en;q=0.9,sq;q=0.8"),
        }
        if options.get("referer"):
            headers["Referer"] = options["referer"]
        if _IMPERSONATE:
            self.client = _http.Session(headers=headers, timeout=40, **_IMPERSONATE)
        else:
            self.client = _http.Client(headers=headers, timeout=40, follow_redirects=True)

    def get(self, url: str, params: dict | None = None):
        wait = self.delay - (time.monotonic() - self._last_request)
        if wait > 0:
            time.sleep(wait)
        last_err = ""
        for attempt in range(3):
            self._last_request = time.monotonic()
            self.requests += 1
            try:
                r = self.client.get(url, params=params)
                if r.status_code in (429, 503, 502, 504):
                    last_err = f"HTTP {r.status_code}"
                    time.sleep(5 * (attempt + 1))
                    continue
                if r.status_code >= 400:
                    raise RuntimeError(f"HTTP {r.status_code} for {url}")
                return r
            except RuntimeError:
                self.errors += 1
                raise
            except Exception as e:  # network errors from either client
                last_err = str(e)[:200]
                log.warning("%s: %s (attempt %d)", self.store_slug, last_err, attempt + 1)
                time.sleep(2 * (attempt + 1))
        self.errors += 1
        raise RuntimeError(f"{self.store_slug}: giving up on {url}: {last_err}")

    def get_json(self, url: str, params: dict | None = None) -> Any:
        r = self.get(url, params=params)
        return json.loads(r.content)

    def get_text(self, url: str, params: dict | None = None) -> str:
        r = self.get(url, params=params)
        return r.text

    def scrape(self) -> Iterator[ScrapedProduct]:
        raise NotImplementedError

    def live(self, external_id: str, url: str) -> dict | None:
        """Fresh sizes/stock for one product, fetched when someone opens it. None = not supported."""
        return None

    def close(self) -> None:
        try:
            self.client.close()
        except Exception:
            pass
