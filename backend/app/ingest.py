"""Run the scrapers, store prices, refresh verdicts and create alerts."""

from __future__ import annotations

import logging
from datetime import datetime, timedelta

import yaml
from sqlalchemy import select
from sqlalchemy.orm import Session

from . import pricing
from .alerts import check_watches
from .config import settings
from .db import SessionLocal
from .models import PriceSnapshot, Product, Store, utcnow
from .scrapers import SCRAPERS, ScrapedProduct

log = logging.getLogger("kursim.ingest")


def load_store_config() -> list[dict]:
    with open(settings.stores_file, encoding="utf-8") as f:
        return yaml.safe_load(f)["stores"]


def sync_stores(session: Session, config: list[dict]) -> dict[str, Store]:
    stores = {s.slug: s for s in session.scalars(select(Store))}
    for c in config:
        s = stores.get(c["slug"])
        if not s:
            s = Store(slug=c["slug"], name=c["name"], website=c["website"])
            session.add(s)
            stores[c["slug"]] = s
        s.name, s.website = c["name"], c["website"]
        s.enabled = c.get("enabled", True)
    session.flush()
    return stores


def refresh_verdict(session: Session, product: Product, now: datetime) -> pricing.Verdict:
    points = [pricing.Point(s.captured_at, s.price, s.original_price) for s in product.snapshots]
    v = pricing.evaluate(points, now=now, window_days=settings.history_window_days,
                         min_history_days=settings.min_history_days)
    product.deal_kind = v.kind
    product.real_discount_pct = v.real_discount_pct
    return v


def upsert(session: Session, store: Store, sp: ScrapedProduct, now: datetime) -> tuple[Product, dict]:
    """Returns the product and what changed (for alerts)."""
    p = session.scalar(select(Product).where(Product.store_id == store.id,
                                             Product.external_id == sp.external_id))
    change = {"new": False, "old_price": None, "old_sizes": None}
    if not p:
        p = Product(store_id=store.id, external_id=sp.external_id, first_seen=now,
                    url=sp.url, name=sp.name, price=sp.price)
        session.add(p)
        change["new"] = True
        for at, price, orig in sp.history:            # demo backfill only
            p.snapshots.append(PriceSnapshot(price=price, original_price=orig, captured_at=at))
    else:
        change["old_price"], change["old_sizes"] = p.price, p.sizes_in_stock

    p.url, p.name = sp.url, sp.name
    p.price, p.original_price, p.currency = sp.price, sp.original_price, sp.currency
    p.image_url = sp.image_url or p.image_url
    p.color = sp.color or p.color
    p.composition = sp.composition or p.composition
    p.gender = sp.gender or p.gender
    p.category = sp.category or p.category
    if sp.sizes_in_stock is not None:
        p.sizes_in_stock = sp.sizes_in_stock
    p.last_seen, p.active = now, True

    # One snapshot per day, plus one whenever the price changes.
    last = p.snapshots[-1] if p.snapshots else None
    if (not last or last.captured_at.date() != now.date()
            or abs(last.price - sp.price) > 0.004 or last.original_price != sp.original_price):
        p.snapshots.append(PriceSnapshot(price=sp.price, original_price=sp.original_price, captured_at=now))
    return p, change


def run_store(session: Session, store: Store, cfg: dict, now: datetime) -> int:
    opts = dict(cfg["real"]) if cfg.get("use_real") and cfg.get("real") else {"type": "demo"}
    scraper = SCRAPERS[opts.pop("type")](store.slug, opts)
    seen_ids: set[int] = set()
    changes = []
    try:
        for sp in scraper.scrape():
            p, change = upsert(session, store, sp, now)
            session.flush()
            refresh_verdict(session, p, now)
            seen_ids.add(p.id)
            changes.append((p, change))
    finally:
        scraper.close()

    # Products not seen for 3 days are hidden (sold out / removed).
    for p in session.scalars(select(Product).where(Product.store_id == store.id, Product.active)):
        if p.id not in seen_ids and p.last_seen < now - timedelta(days=3):
            p.active = False

    store.last_scraped_at = now
    check_watches(session, changes)
    return len(seen_ids)


def run_all(only: str | None = None) -> dict[str, int | str]:
    now = utcnow()
    results: dict[str, int | str] = {}
    config = load_store_config()
    with SessionLocal() as session:
        stores = sync_stores(session, config)
        session.commit()
        for cfg in config:
            if only and cfg["slug"] != only:
                continue
            store = stores[cfg["slug"]]
            if not store.enabled:
                continue
            try:
                results[cfg["slug"]] = run_store(session, store, cfg, now)
                session.commit()
            except Exception as e:  # one broken store must not stop the others
                session.rollback()
                log.exception("store %s failed", cfg["slug"])
                results[cfg["slug"]] = f"error: {e}"
    return results
