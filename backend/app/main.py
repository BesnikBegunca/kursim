from __future__ import annotations

import logging
from contextlib import asynccontextmanager
from datetime import timedelta
from typing import Annotated, Literal

from fastapi import Depends, FastAPI, Header, HTTPException, Query
from fastapi.responses import HTMLResponse
from fastapi.middleware.cors import CORSMiddleware
from sqlalchemy import func, or_, select
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session, selectinload

from . import matching, pricing, schemas
from .config import settings
from .db import get_session, init_db
from .models import Alert, Device, PriceSnapshot, Product, Store, Watch, utcnow

logging.basicConfig(level=logging.INFO, format="%(asctime)s %(levelname)s %(name)s: %(message)s")
logging.getLogger("kursim").setLevel(logging.INFO)
log = logging.getLogger("kursim.api")


@asynccontextmanager
async def lifespan(app: FastAPI):
    init_db()
    scheduler = None
    if settings.scrape_every_hours > 0:
        from apscheduler.schedulers.background import BackgroundScheduler

        from .ingest import run_all

        scheduler = BackgroundScheduler()
        scheduler.add_job(run_all, "interval", hours=settings.scrape_every_hours,
                          next_run_time=utcnow() + timedelta(seconds=10))
        scheduler.start()
    yield
    if scheduler:
        scheduler.shutdown()


app = FastAPI(title="Kursim API", version="0.1.0", lifespan=lifespan)
app.add_middleware(CORSMiddleware, allow_origins=["*"], allow_methods=["*"], allow_headers=["*"])

DB = Annotated[Session, Depends(get_session)]


def device_id(x_device_id: Annotated[str | None, Header()] = None) -> str | None:
    return x_device_id


DeviceId = Annotated[str | None, Depends(device_id)]


def get_or_create_device(session: Session, did: str | None) -> Device:
    if not did or len(did) > 64:
        raise HTTPException(400, "X-Device-Id header mungon")
    d = session.get(Device, did)
    if not d:
        try:
            with session.begin_nested():
                d = Device(id=did)
                session.add(d)
                session.flush()
        except IntegrityError:  # two requests from the same phone at once
            d = session.get(Device, did)
    return d


def watched_ids(session: Session, did: str | None) -> set[int]:
    if not did:
        return set()
    return set(session.scalars(select(Watch.product_id).where(Watch.device_id == did)))


def card(p: Product, watched: set[int] = frozenset()) -> schemas.ProductCard:
    return schemas.ProductCard(
        id=p.id, store=schemas.StoreOut.model_validate(p.store, from_attributes=True), name=p.name,
        url=p.url, image_url=p.image_url, price=p.price, original_price=p.original_price,
        currency=p.currency, shown_discount_pct=p.shown_discount_pct, deal_kind=p.deal_kind,
        real_discount_pct=p.real_discount_pct, sizes_in_stock=p.sizes_in_stock, color=p.color,
        watched=p.id in watched,
    )


def _product(session: Session, pid: int) -> Product:
    p = session.get(Product, pid, options=[selectinload(Product.store), selectinload(Product.snapshots)])
    if not p:
        raise HTTPException(404, "Produkti nuk u gjet")
    return p


def alternatives(session: Session, p: Product, min_score: int = 60, limit: int = 10):
    q = (select(Product).join(Store).options(selectinload(Product.store))
         .where(Product.active, Store.enabled, Product.id != p.id, Product.store_id != p.store_id))
    if p.gender:
        q = q.where((Product.gender == p.gender) | (Product.gender.is_(None)))
    if p.category:
        q = q.where(Product.category == p.category)
    scored = []
    for other in session.scalars(q.limit(800)):
        s = matching.score(p, other)
        s = matching.blend_with_image(s, p.embedding, other.embedding)
        if s >= min_score:
            scored.append((other, s))
    scored.sort(key=lambda t: (-t[1], t[0].price))
    return scored[:limit]


# ---------- catalogue ----------

@app.get("/health")
def health():
    return {"ok": True}


@app.get("/stores", response_model=list[schemas.StoreOut])
def stores(session: DB):
    return session.scalars(select(Store).where(Store.enabled).order_by(Store.name)).all()


CATEGORY_LABELS = {
    "jacket": "Xhaketa", "coat": "Pallto", "jeans": "Xhinse", "pants": "Pantallona", "knit": "Triko",
    "shirt": "Këmisha", "tee": "Bluza", "dress": "Fustane", "skirt": "Funde", "shoes": "Këpucë",
    "bag": "Çanta",
}


@app.get("/categories", response_model=list[schemas.CategoryOut])
def categories(session: DB):
    rows = session.execute(
        select(Product.category, func.count()).join(Store)
        .where(Product.active, Store.enabled, Product.category.is_not(None))
        .group_by(Product.category).order_by(func.count().desc())
    ).all()
    return [schemas.CategoryOut(slug=c, label=CATEGORY_LABELS.get(c, c.title()), count=n) for c, n in rows]


@app.get("/summary", response_model=schemas.Summary)
def summary(session: DB):
    active = select(func.count()).select_from(Product).join(Store).where(Product.active, Store.enabled)
    return schemas.Summary(
        products=session.scalar(active) or 0,
        with_discount=session.scalar(active.where(Product.original_price > Product.price)) or 0,
        real=session.scalar(active.where(Product.deal_kind.in_(["real", "lowest"]))) or 0,
        fake=session.scalar(active.where(Product.deal_kind == "fake")) or 0,
        stores=session.scalar(select(func.count()).select_from(Store).where(Store.enabled)) or 0,
        new_sales=session.scalar(active.where(Product.sale_since >= utcnow() - timedelta(hours=48))) or 0,
    )


@app.get("/products", response_model=list[schemas.ProductCard])
def products(
    session: DB, did: DeviceId,
    q: str | None = None,
    store: str | None = None,
    stores: str | None = None,          # comma list, e.g. "zara,mango" (the user's favourite stores)
    category: str | None = None,
    deal: Literal["any", "discounted", "real", "fake", "lowest", "new_sale"] = "discounted",
    sort: Literal["best", "price", "discount", "newest"] = "best",
    limit: int = Query(30, le=100),
    offset: int = 0,
):
    stmt = (select(Product).join(Store).options(selectinload(Product.store))
            .where(Product.active, Store.enabled))
    if q:
        for word in q.split():
            stmt = stmt.where(Product.name.ilike(f"%{word}%"))
    if store:
        stmt = stmt.where(Store.slug == store)
    elif stores:
        stmt = stmt.where(Store.slug.in_([x for x in stores.split(",") if x]))
    if category:
        stmt = stmt.where(Product.category == category)
    if deal == "discounted":
        stmt = stmt.where(or_(Product.original_price > Product.price,
                              Product.deal_kind.in_(["real", "lowest"])))
    elif deal == "real":
        stmt = stmt.where(Product.deal_kind.in_(["real", "lowest"]))
    elif deal in ("fake", "lowest"):
        stmt = stmt.where(Product.deal_kind == deal)
    elif deal == "new_sale":  # went on sale in the last 48 hours
        stmt = stmt.where(Product.sale_since >= utcnow() - timedelta(hours=48))

    if deal == "new_sale" and sort == "best":
        stmt = stmt.order_by(Product.sale_since.desc(), Product.id)
    elif sort == "price":
        stmt = stmt.order_by(Product.price)
    elif sort == "newest":
        stmt = stmt.order_by(Product.first_seen.desc())
    elif sort == "discount":
        stmt = stmt.order_by(func.coalesce(Product.real_discount_pct, -100).desc())
    else:  # best: real deals first, then by real discount
        rank = func.coalesce(Product.real_discount_pct, 0)
        stmt = stmt.order_by((Product.deal_kind == "fake").asc(), rank.desc())
    rows = session.scalars(stmt.offset(offset).limit(limit)).all()
    w = watched_ids(session, did)
    return [card(p, w) for p in rows]


@app.get("/products/{pid}", response_model=schemas.ProductDetail)
def product_detail(pid: int, session: DB, did: DeviceId):
    p = _product(session, pid)
    now = utcnow()
    v = pricing.evaluate([pricing.Point(s.captured_at, s.price, s.original_price) for s in p.snapshots]
                         + [pricing.Point(now, p.price, p.original_price)],
                         now=now, window_days=settings.history_window_days,
                         min_history_days=settings.min_history_days)
    best = None
    cheaper = [(o, s) for o, s in alternatives(session, p) if o.price < p.price]
    if cheaper:
        o, s = min(cheaper, key=lambda t: (t[0].price, -t[1]))
        best = schemas.Alternative(product=card(o), score=s, difference=round(o.price - p.price, 2))
    base = card(p, watched_ids(session, did)).model_dump()
    return schemas.ProductDetail(
        **base, images=p.images or ([p.image_url] if p.image_url else []), sale_since=p.sale_since,
        composition=p.composition, category=p.category, last_seen=p.last_seen,
        verdict=schemas.VerdictOut(
            kind=v.kind, reason=v.reason, usual_price=v.usual_price, min_price=v.min_price,
            max_price=v.max_price, median_price=v.median_price, inflated_from=v.inflated_from,
            inflated_days_before_sale=v.inflated_days_before_sale, price_since=v.price_since),
        best_alternative=best,
    )


@app.get("/products/{pid}/history", response_model=list[schemas.PricePoint])
def history(pid: int, session: DB, days: int = Query(90, ge=7, le=730)):
    since = utcnow() - timedelta(days=days)
    snaps = session.scalars(select(PriceSnapshot).where(PriceSnapshot.product_id == pid,
                                                        PriceSnapshot.captured_at >= since)
                            .order_by(PriceSnapshot.captured_at)).all()
    p = session.get(Product, pid)
    if not p:
        raise HTTPException(404, "Produkti nuk u gjet")
    if not snaps:  # price unchanged during the window: start the line at the window's start
        older = session.scalars(select(PriceSnapshot).where(PriceSnapshot.product_id == pid)
                                .order_by(PriceSnapshot.captured_at.desc()).limit(1)).first()
        if older:
            snaps = [older]
    by_day = {}
    for s in snaps:
        by_day[max(s.captured_at, since).date()] = (s.price, s.original_price)
    by_day[utcnow().date()] = (p.price, p.original_price)
    return [schemas.PricePoint(date=d, price=pr, original_price=orig) for d, (pr, orig) in sorted(by_day.items())]


@app.get("/products/{pid}/compare", response_model=schemas.CompareOut)
def compare(pid: int, session: DB, did: DeviceId, min_score: int = Query(60, ge=0, le=100)):
    p = _product(session, pid)
    w = watched_ids(session, did)
    alts = sorted(alternatives(session, p, min_score=min_score, limit=20), key=lambda t: t[0].price)
    return schemas.CompareOut(
        product=card(p, w),
        alternatives=[schemas.Alternative(product=card(o, w), score=s,
                                          difference=round(o.price - p.price, 2)) for o, s in alts],
    )


# ---------- device, watches, alerts ----------

@app.post("/device", response_model=schemas.SettingsIO)
def register_device(body: schemas.DeviceIn, session: DB, did: DeviceId):
    d = get_or_create_device(session, did)
    if body.push_token:
        d.push_token = body.push_token[:300]
        d.platform = body.platform or d.platform or "ios"
    session.commit()
    return schemas.SettingsIO(notify_any_drop=d.notify_any_drop, notify_size_back=d.notify_size_back,
                              only_real=d.only_real, notify_sales=d.notify_sales is not False)


@app.put("/device/settings", response_model=schemas.SettingsIO)
def update_settings(body: schemas.SettingsIO, session: DB, did: DeviceId):
    d = get_or_create_device(session, did)
    d.notify_any_drop, d.notify_size_back, d.only_real = body.notify_any_drop, body.notify_size_back, body.only_real
    d.notify_sales = body.notify_sales
    session.commit()
    return body


def _watch_out(w: Watch) -> schemas.WatchOut:
    return schemas.WatchOut(id=w.id, product=card(w.product, {w.product_id}), target_price=w.target_price,
                            size=w.size, reached=w.target_price is not None and w.product.price <= w.target_price)


@app.get("/watches", response_model=list[schemas.WatchOut])
def list_watches(session: DB, did: DeviceId):
    d = get_or_create_device(session, did)
    rows = session.scalars(select(Watch).where(Watch.device_id == d.id)
                           .options(selectinload(Watch.product).selectinload(Product.store))
                           .order_by(Watch.created_at.desc())).all()
    session.commit()
    return [_watch_out(w) for w in rows]


@app.post("/watches", response_model=schemas.WatchOut)
def add_watch(body: schemas.WatchIn, session: DB, did: DeviceId):
    d = get_or_create_device(session, did)
    p = _product(session, body.product_id)
    w = session.scalar(select(Watch).where(Watch.device_id == d.id, Watch.product_id == p.id))
    if not w:
        w = Watch(device_id=d.id, product_id=p.id)
        session.add(w)
    w.target_price = body.target_price if body.target_price is not None else round(p.price * 0.85, 2)
    w.size = body.size
    session.commit()
    session.refresh(w)
    return _watch_out(w)


@app.delete("/watches/{product_id}")
def remove_watch(product_id: int, session: DB, did: DeviceId):
    d = get_or_create_device(session, did)
    w = session.scalar(select(Watch).where(Watch.device_id == d.id, Watch.product_id == product_id))
    if w:
        session.delete(w)
        session.commit()
    return {"ok": True}


@app.get("/alerts", response_model=list[schemas.AlertOut])
def list_alerts(session: DB, did: DeviceId, limit: int = Query(50, le=200)):
    d = get_or_create_device(session, did)
    rows = session.scalars(select(Alert).where(Alert.device_id == d.id)
                           .order_by(Alert.created_at.desc()).limit(limit)).all()
    session.commit()
    return rows


@app.post("/alerts/read")
def mark_alerts_read(session: DB, did: DeviceId):
    d = get_or_create_device(session, did)
    for a in session.scalars(select(Alert).where(Alert.device_id == d.id, Alert.read.is_(False))):
        a.read = True
    session.commit()
    return {"ok": True}


_live_cache: dict[int, tuple[float, schemas.LiveOut]] = {}


@app.get("/products/{pid}/live", response_model=schemas.LiveOut)
def live(pid: int, session: DB):
    """Fresh sizes/stock straight from the store, for the product page."""
    import time

    hit = _live_cache.get(pid)
    if hit and time.time() - hit[0] < 600:
        return hit[1]
    p = _product(session, pid)
    from .ingest import load_store_config
    from .scrapers import SCRAPERS

    cfg = next((c for c in load_store_config() if c["slug"] == p.store.slug), None)
    out = schemas.LiveOut(supported=False)
    if cfg and cfg.get("use_real") and cfg.get("real"):
        opts = dict(cfg["real"])
        opts["delay"] = 0
        scraper = SCRAPERS[opts.pop("type")](p.store.slug, opts)
        try:
            data = scraper.live(p.external_id, p.url)
            if data is not None:
                out = schemas.LiveOut(supported=True, sizes=[schemas.LiveSize(**s) for s in data.get("sizes", [])])
                in_stock = [s.name for s in out.sizes if s.in_stock and s.name]
                if in_stock != (p.sizes_in_stock or []):
                    p.sizes_in_stock = in_stock
                    session.commit()
        except Exception as e:
            log.warning("live %s: %s", pid, e)
        finally:
            scraper.close()
    _live_cache[pid] = (time.time(), out)
    return out


@app.post("/admin/scrape")
def trigger_scrape(x_admin_key: Annotated[str | None, Header()] = None, store: str | None = None):
    import os

    key = os.environ.get("ADMIN_KEY")
    if not key or x_admin_key != key:
        raise HTTPException(403, "forbidden")
    from .ingest import run_all_in_background

    started = run_all_in_background(store)
    return {"started": started, "note": "running in background; see logs" if started else "already running"}


# ---------- public pages (App Store needs a privacy policy and a support URL) ----------

from .pages import PRIVACY_HTML, SUPPORT_HTML  # noqa: E402


@app.get("/privacy", response_class=HTMLResponse, include_in_schema=False)
def privacy_page():
    return PRIVACY_HTML


@app.get("/support", response_class=HTMLResponse, include_in_schema=False)
def support_page():
    return SUPPORT_HTML
