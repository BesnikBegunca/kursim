"""Generic scraper for stores whose product pages carry schema.org Product JSON-LD
(Mango, LC Waikiki, Reserved and many others).

options:
  listing_urls:   sale/category pages to crawl for product links
  link_pattern:   regex that matches product URLs in the listing HTML
  max_products:   safety cap per run (default 300)
  original_price_pattern: optional regex with one group for the crossed-out price in the HTML
  gender
"""

from __future__ import annotations

import json
import re
from typing import Iterator
from urllib.parse import urljoin

from .base import BaseScraper, ScrapedProduct, guess_category

LD_RE = re.compile(r'<script[^>]+application/ld\+json[^>]*>(.*?)</script>', re.S | re.I)


def _num(v) -> float | None:
    if v is None:
        return None
    try:
        return round(float(str(v).replace(",", ".")), 2)
    except ValueError:
        return None


def find_product_ld(html: str) -> dict | None:
    for raw in LD_RE.findall(html):
        try:
            data = json.loads(raw.strip())
        except json.JSONDecodeError:
            continue
        stack = data if isinstance(data, list) else [data]
        while stack:
            node = stack.pop()
            if isinstance(node, dict):
                t = node.get("@type")
                if t == "Product" or (isinstance(t, list) and "Product" in t):
                    return node
                stack.extend(node.get("@graph", []) if isinstance(node.get("@graph"), list) else [])
            elif isinstance(node, list):
                stack.extend(node)
    return None


def parse_product(html: str, url: str, options: dict) -> ScrapedProduct | None:
    ld = find_product_ld(html)
    if not ld:
        return None
    offers = ld.get("offers") or {}
    if isinstance(offers, list):
        offers = offers[0] if offers else {}
    if offers.get("@type") == "AggregateOffer":
        price = _num(offers.get("lowPrice"))
    else:
        price = _num(offers.get("price"))
    if not price:
        return None

    original = None
    pat = options.get("original_price_pattern")
    if pat:
        m = re.search(pat, html)
        if m:
            original = _num(m.group(1))
    if original and original <= price:
        original = None

    image = ld.get("image")
    if isinstance(image, list):
        image = image[0] if image else None
    if isinstance(image, dict):
        image = image.get("url")
    name = (ld.get("name") or "").strip()
    return ScrapedProduct(
        external_id=str(ld.get("sku") or ld.get("productID") or ld.get("mpn") or url),
        name=name,
        url=url,
        price=price,
        original_price=original,
        currency=offers.get("priceCurrency", "EUR"),
        image_url=image,
        color=ld.get("color"),
        composition=ld.get("material"),
        gender=options.get("gender"),
        category=guess_category(name, ld.get("category")),
    )


class JsonLdScraper(BaseScraper):
    def scrape(self) -> Iterator[ScrapedProduct]:
        pattern = re.compile(self.options["link_pattern"])
        cap = int(self.options.get("max_products", 300))
        seen: set[str] = set()
        for listing in self.options["listing_urls"]:
            html = self.get(listing).text
            for href in pattern.findall(html):
                url = urljoin(listing, href if isinstance(href, str) else href[0])
                if url in seen:
                    continue
                seen.add(url)
                if len(seen) > cap:
                    return
                try:
                    p = parse_product(self.get(url).text, url, self.options)
                except RuntimeError:
                    continue
                if p:
                    yield p
