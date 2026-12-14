"""Inditex stores: Zara (its own JSON) and the itxrest family
(Bershka, Pull&Bear, Stradivarius, Massimo Dutti, Oysho).

These read the same JSON the stores' own websites load, for the whole catalogue of one
country site (Kosovo = "xk"). Every product of every category is collected once.
"""

from __future__ import annotations

import logging
from typing import Iterator

from .base import BaseScraper, ScrapedProduct, cents, guess_category, guess_gender, slugify

log = logging.getLogger("kursim.scrapers.inditex")


class ZaraScraper(BaseScraper):
    """options: country ('xk'), lang ('en'), max_categories (optional, for testing)."""

    def scrape(self) -> Iterator[ScrapedProduct]:
        cc, lang = self.options.get("country", "xk"), self.options.get("lang", "en")
        base = f"https://www.zara.com/{cc}/{lang}"
        tree = self.get_json(f"{base}/categories", params={"ajax": "true"})

        leaves: list[tuple[int, str, str]] = []

        def walk(c: dict, path: str, section: str) -> None:
            subs = c.get("subcategories") or []
            if not subs:
                if c.get("layout") == "products-category-view" and not c.get("redirectCategoryId"):
                    leaves.append((c["id"], f"{path}/{c.get('name', '')}", section))
                return
            for s in subs:
                walk(s, f"{path}/{c.get('name', '')}", section)

        for c in tree.get("categories", []):
            walk(c, "", c.get("sectionName") or c.get("name") or "")
        limit = int(self.options.get("max_categories") or 0)
        if limit:
            leaves = leaves[:limit]
        log.info("zara: %d categories", len(leaves))

        seen: set[str] = set()
        for cat_id, path, section in leaves:
            try:
                data = self.get_json(f"{base}/category/{cat_id}/products", params={"ajax": "true"})
            except RuntimeError as e:
                log.warning("zara category %s: %s", cat_id, e)
                continue
            for group in data.get("productGroups", []):
                for el in group.get("elements", []):
                    for comp in el.get("commercialComponents", []) or []:
                        p = self._parse(comp, base, section, path)
                        if p and p.external_id not in seen:
                            seen.add(p.external_id)
                            yield p

    def _parse(self, c: dict, base: str, section: str, path: str) -> ScrapedProduct | None:
        if c.get("type") not in (None, "Product"):
            return None
        colors = (c.get("detail") or {}).get("colors") or [{}]
        col = colors[0]
        price = cents(col.get("price") or c.get("price"))
        if not price:
            return None
        old = cents(col.get("oldPrice") or c.get("oldPrice") or col.get("originalPrice"))
        seo = c.get("seo") or {}
        url = f"{base}/{seo.get('keyword', 'product')}-p{seo.get('seoProductId', c.get('id'))}.html"
        images = []
        for m in (col.get("xmedia") or c.get("xmedia") or []):
            if m.get("type") == "image":
                u = (m.get("url") or "").replace("{width}", "750") or \
                    (m.get("extraInfo") or {}).get("deliveryUrl")
                if u and u not in images:
                    images.append(u)
            if len(images) >= 6:
                break
        img = images[0] if images else None
        name = (c.get("name") or "").strip().capitalize()
        return ScrapedProduct(
            external_id=str(c.get("id")),
            name=name,
            url=url,
            price=price,
            original_price=old if old and old > price else None,
            image_url=img,
            images=images or None,
            color=col.get("name"),
            gender=guess_gender(c.get("sectionName"), section),
            category=guess_category(name, c.get("familyName"), c.get("subfamilyName"), path),
        )


    def live(self, external_id: str, url: str) -> dict | None:
        data = self.get_json(url.split("?")[0], params={"ajax": "true"})
        prod = data.get("product") or {}
        colors = (prod.get("detail") or {}).get("colors") or []
        col = next((c for c in colors if str(c.get("productId")) == str(external_id)), colors[0] if colors else {})
        sizes = [{"name": s.get("name"), "in_stock": s.get("availability") == "in_stock",
                  "soon": s.get("availability") == "coming_soon"} for s in col.get("sizes") or []]
        return {"sizes": sizes}


class ItxRestScraper(BaseScraper):
    """Bershka / Pull&Bear / Stradivarius / Massimo Dutti / Oysho.

    options: host ('https://www.bershka.com'), store_id, catalog_id, country ('xk'),
             language_id (-1 = English), batch (product details per request), max_categories.
    """

    def scrape(self) -> Iterator[ScrapedProduct]:
        o = self.options
        host, store, catalog = o["host"].rstrip("/"), o["store_id"], o.get("catalog_id", 1)
        lang = o.get("language_id", -1)
        params = {"languageId": lang, "appId": 1}

        tree = self.get_json(f"{host}/itxrest/2/catalog/store/{store}/{catalog}/category",
                             params={**params, "typeCatalog": 1})
        leaves: list[tuple[int, str]] = []

        def walk(c: dict, path: str) -> None:
            subs = c.get("subcategories") or []
            name = c.get("nameEn") or c.get("name") or ""
            if not subs:
                leaves.append((c["id"], f"{path}/{name}"))
            for s in subs:
                walk(s, f"{path}/{name}")

        for c in tree.get("categories", []):
            walk(c, "")
        limit = int(o.get("max_categories") or 0)
        if limit:
            leaves = leaves[:limit]
        log.info("%s: %d categories", self.store_slug, len(leaves))

        # 1) every product id, remembering one category path for gender/category hints
        ids: dict[int, str] = {}
        for cat_id, path in leaves:
            try:
                d = self.get_json(f"{host}/itxrest/3/catalog/store/{store}/{catalog}/category/{cat_id}/product",
                                  params=params)
            except RuntimeError as e:
                log.warning("%s category %s: %s", self.store_slug, cat_id, e)
                continue
            for pid in d.get("productIds") or []:
                ids.setdefault(int(pid), path)
        log.info("%s: %d unique products", self.store_slug, len(ids))

        # 2) details in batches
        batch = int(o.get("batch", 20))
        all_ids = list(ids)
        for i in range(0, len(all_ids), batch):
            chunk = all_ids[i:i + batch]
            try:
                d = self.get_json(f"{host}/itxrest/3/catalog/store/{store}/{catalog}/productsArray",
                                  params={**params, "productIds": ",".join(map(str, chunk))})
            except RuntimeError as e:
                log.warning("%s products batch %d: %s", self.store_slug, i, e)
                continue
            for prod in d.get("products", []):
                p = self._parse(prod, ids.get(int(prod.get("id", 0)), ""))
                if p:
                    yield p

    def _parse(self, prod: dict, path: str) -> ScrapedProduct | None:
        summaries = prod.get("bundleProductSummaries") or [prod]
        s0 = summaries[0]
        detail = s0.get("detail") or prod.get("detail") or {}
        colors = detail.get("colors") or [{}]
        col = colors[0]
        price = old = None
        in_stock = []
        for size in col.get("sizes") or []:
            price = price or cents(size.get("price"))
            old = old or cents(size.get("oldPrice"))
            if size.get("visibilityValue", "SHOW") == "SHOW" and size.get("isBuyable", True):
                in_stock.append(size.get("name"))
        if not price:
            return None

        images: list[str] = []
        for xm in detail.get("xmedia") or []:
            for item in xm.get("xmediaItems") or []:
                for m in item.get("medias") or []:
                    u = (m.get("extraInfo") or {}).get("deliveryUrl")
                    if u and u not in images and not u.split("?")[0].endswith((".mp4", ".m3u8")):
                        images.append(u)
            if images:
                break  # first colour only
        images = images[:6]
        img = images[0] if images else None

        name = (prod.get("nameEn") or prod.get("name") or "").strip()
        local_name = (prod.get("name") or name).strip()
        pid = prod.get("id")
        url = f"{self.options['host'].rstrip('/')}/{self.options.get('country', 'xk')}/{slugify(local_name)}-c0p{pid}.html"
        family = (detail.get("familyInfo") or {}).get("familyName") or prod.get("familyNameEN")
        subfamily = (detail.get("subfamilyInfo") or {}).get("subFamilyName") or prod.get("subFamilyNameEN")
        composition = " ".join(
            f"{c.get('percentage', '')}% {c.get('name', '')}"
            for part in (detail.get("composition") or []) for c in (part.get("composition") or [])
        ) or None
        return ScrapedProduct(
            external_id=str(pid),
            name=name,
            url=url,
            price=price,
            original_price=old if old and old > price else None,
            image_url=img,
            images=images or None,
            color=col.get("name"),
            composition=composition,
            gender=guess_gender(prod.get("sectionNameEN"), path),
            category=guess_category(name, family, subfamily, path),
            sizes_in_stock=[s for s in in_stock if s],
        )

    def live(self, external_id: str, url: str) -> dict | None:
        o = self.options
        host, store, catalog = o["host"].rstrip("/"), o["store_id"], o.get("catalog_id", 1)
        d = self.get_json(f"{host}/itxrest/3/catalog/store/{store}/{catalog}/productsArray",
                          params={"languageId": o.get("language_id", -1), "appId": 1, "productIds": external_id})
        prods = d.get("products") or []
        if not prods:
            return {"sizes": []}
        prod = prods[0]
        s0 = (prod.get("bundleProductSummaries") or [prod])[0]
        col = ((s0.get("detail") or {}).get("colors") or [{}])[0]
        sizes = [{"name": s.get("name"),
                  "in_stock": bool(s.get("isBuyable", True)) and s.get("visibilityValue", "SHOW") == "SHOW",
                  "soon": s.get("visibilityValue") == "COMING_SOON" or s.get("backSoon") == "1"}
                 for s in col.get("sizes") or []]
        return {"sizes": sizes}
