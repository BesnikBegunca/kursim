"""Run the scrapers, store prices, refresh verdicts and create alerts."""

from __future__ import annotations

import logging
import threading
import time
from concurrent.futures import ThreadPoolExecutor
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
_run_lock = threading.Lock()
COMMIT_EVERY = 200


def load_store_config() -> list[dict]:
    with open(settings.stores_file, encoding="utf-8") as f:
        return yaml.safe_load(f)["stores"]


def sync_stores(session: Session, config: list[dict]) -> dict[str, Store]:
    stores = {s.slug: s for s in session.scalars(select(Store))}
    configured = set()
    for c in config:
        configured.add(c["slug"])
        s = stores.get(c["slug"])
        if not s:
            s = Store(slug=c["slug"], name=c["name"], website=c["website"])
            session.add(s)
            stores[c["slug"]] = s
        s.name, s.website = c["name"], c["website"]
        s.enabled = c.get("enabled", True)
    for slug, s in stores.items():  # stores removed from stores.yaml are hidden
        if slug not in configured:
            s.enabled = False
    session.flush()
    return stores


def refresh_verdict(product: Product, now: datetime) -> pricing.Verdict:
    points = [pricing.Point(s.captured_at, s.price, s.original_price) for s in product.snapshots]
    # Snapshots are stored only when the price changes, so add "today" explicitly.
    points.append(pricing.Point(now, product.price, product.original_price))
    v = pricing.evaluate(points, now=now, window_days=settings.history_window_days,
                         min_history_days=settings.min_history_days)
    product.deal_kind = v.kind
    product.real_discount_pct = v.real_discount_pct
    return v


def upsert(session: Session, store: Store, sp: ScrapedProduct, now: datetime) -> tuple[Product, dict]:
    """Returns the product and what changed (for alerts)."""
    p = session.scalar(select(Product).where(Product.store_id == store.id,
                                             Product.external_id == sp.external_id))
    change = {"new": False, "old_price": None, "old_sizes": None, "sale_started": False}
    if not p:
        p = Product(store_id=store.id, external_id=sp.external_id, first_seen=now,
                    url=sp.url, name=sp.name, price=sp.price)
        session.add(p)
        change["new"] = True
        for at, price, orig in sp.history:            # demo backfill only
            p.snapshots.append(PriceSnapshot(price=price, original_price=orig, captured_at=at))
    else:
        change["old_price"], change["old_sizes"] = p.price, p.sizes_in_stock

    p.url, p.name = sp.url[:500], sp.name[:255]
    was_on_sale = (not change["new"]) and bool(p.original_price and p.original_price > p.price)
    p.price, p.original_price, p.currency = sp.price, sp.original_price, sp.currency
    on_sale_now = bool(sp.original_price and sp.original_price > sp.price)
    if on_sale_now and (not was_on_sale or not p.sale_since):
        p.sale_since = now
        change["sale_started"] = True
    elif not on_sale_now:
        p.sale_since = None
    p.image_url = (sp.image_url or p.image_url or None)
    if sp.images:
        p.images = [u[:500] for u in sp.images]
    if p.image_url:
        p.image_url = p.image_url[:500]
    p.color = (sp.color or p.color or None)
    p.composition = sp.composition or p.composition
    p.gender = sp.gender or p.gender
    p.category = sp.category or p.category
    if sp.sizes_in_stock is not None:
        p.sizes_in_stock = sp.sizes_in_stock
    p.last_seen, p.active = now, True

    # A snapshot only when the price (or crossed-out price) changes — keeps the DB small.
    last = p.snapshots[-1] if p.snapshots else None
    if not last or abs(last.price - sp.price) > 0.004 or last.original_price != sp.original_price:
        p.snapshots.append(PriceSnapshot(price=sp.price, original_price=sp.original_price, captured_at=now))
    return p, change


def run_store(slug: str, cfg: dict, now: datetime) -> int | str:
    started = time.monotonic()
    opts = dict(cfg["real"]) if cfg.get("use_real") and cfg.get("real") else {"type": "demo"}
    scraper = SCRAPERS[opts.pop("type")](slug, opts)
    seen_ids: set[int] = set()
    changes = []
    sale_starts = 0
    with SessionLocal() as session:
        store = session.scalar(select(Store).where(Store.slug == slug))
        try:
            for sp in scraper.scrape():
                try:
                    with session.begin_nested():  # one bad product must not undo the others
                        p, change = upsert(session, store, sp, now)
                        session.flush()
                        refresh_verdict(p, now)
                except Exception:
                    log.exception("%s: could not save %s", slug, sp.external_id)
                    continue
                seen_ids.add(p.id)
                if change["sale_started"] and not change["new"]:
                    sale_starts += 1
                if not change["new"]:
                    changes.append((p, change))
                if len(seen_ids) % COMMIT_EVERY == 0:
                    session.commit()
                    log.info("%s: %d products saved so far", slug, len(seen_ids))
            session.commit()
        except Exception as e:
            session.rollback()
            log.exception("store %s failed after %d products", slug, len(seen_ids))
            if not seen_ids:
                return f"error: {e}"
        finally:
            scraper.close()

        if seen_ids:
            # Hide demo rows and products that disappeared from the store.
            for p in session.scalars(select(Product).where(Product.store_id == store.id, Product.active)):
                if p.id not in seen_ids and ("/demo/" in p.url or p.last_seen < now - timedelta(days=2)):
                    p.active = False
            store.last_scraped_at = now
            check_watches(session, changes)
            session.commit()
            maybe_announce_sale(session, store, sale_starts, now)
    log.info("%s: done, %d products in %.0fs (%d requests, %d errors)", slug, len(seen_ids),
             time.monotonic() - started, scraper.requests, scraper.errors)
    return len(seen_ids)


def maybe_announce_sale(session: Session, store: Store, sale_starts: int, now: datetime) -> None:
    """Many products went on sale in one scrape: the store's season sale has started."""
    if sale_starts < settings.sale_start_min_products:
        return
    if store.sale_announced_at and store.sale_announced_at > now - timedelta(days=20):
        return
    from .alerts import broadcast_sale_start

    sent = broadcast_sale_start(session, store, sale_starts)
    store.sale_announced_at = now
    session.commit()
    log.info("%s: sale started (%d products) — announced to %d devices", store.slug, sale_starts, sent)


def run_all(only: str | None = None) -> dict[str, int | str]:
    if not _run_lock.acquire(blocking=False):
        log.info("a scrape is already running; skipping")
        return {"status": "already running"}
    try:
        now = utcnow()
        config = load_store_config()
        with SessionLocal() as session:
            sync_stores(session, config)
            session.commit()
        todo = [c for c in config if (not only or c["slug"] == only) and c.get("enabled", True)]
        with ThreadPoolExecutor(max_workers=int(settings.scrape_workers)) as pool:
            futures = {c["slug"]: pool.submit(run_store, c["slug"], c, now) for c in todo}
            results = {}
            for slug, f in futures.items():
                try:
                    results[slug] = f.result()
                except Exception as e:  # pragma: no cover
                    log.exception("store %s crashed", slug)
                    results[slug] = f"error: {e}"
        log.info("scrape finished: %s", results)
        if settings.image_matching:
            _run_embedder()
        return results
    finally:
        _run_lock.release()


def run_all_in_background(only: str | None = None) -> bool:
    if _run_lock.locked():
        return False
    threading.Thread(target=run_all, args=(only,), daemon=True, name="scrape").start()
    return True


def _run_embedder() -> None:
    """Image embeddings run in their own process so the model's memory is freed afterwards."""
    import subprocess
    import sys

    try:
        subprocess.run([sys.executable, "-m", "app.embed"], timeout=3 * 3600, check=False)
    except Exception:
        log.exception("embedder failed")
