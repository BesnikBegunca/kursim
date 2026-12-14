from __future__ import annotations

import logging

from sqlalchemy import select
from sqlalchemy.orm import Session

from .models import Alert, Device, Product, Watch
from .notifier import send_push

log = logging.getLogger("kursim.alerts")


def _eur(v: float) -> str:
    return f"€{v:.2f}"


def check_watches(session: Session, changes: list[tuple[Product, dict]]) -> list[Alert]:
    created: list[Alert] = []
    by_id = {p.id: (p, c) for p, c in changes if not c["new"]}
    if not by_id:
        return created

    watches = session.scalars(select(Watch).where(Watch.product_id.in_(by_id.keys()))).all()
    for w in watches:
        p, change = by_id[w.product_id]
        device = session.get(Device, w.device_id)
        if not device:
            continue
        old_price, old_sizes = change["old_price"], change["old_sizes"] or []
        label = f"{p.store.name} · {p.name}"
        new: list[Alert] = []

        hit_target = w.target_price is not None and p.price <= w.target_price
        already = w.last_notified_price is not None and p.price >= w.last_notified_price - 0.004
        if hit_target and not already:
            new.append(Alert(kind="target", title=f"Ra nën objektivin: {label}",
                             body=f"{_eur(p.price)} (objektivi {_eur(w.target_price)})."))
        elif (device.notify_any_drop and old_price and p.price < old_price - 0.004
              and (not device.only_real or p.deal_kind in ("real", "lowest"))):
            new.append(Alert(kind="drop", title=f"Ra çmimi: {label}",
                             body=f"{_eur(old_price)} → {_eur(p.price)}."))

        if (device.notify_size_back and w.size and p.sizes_in_stock
                and w.size in p.sizes_in_stock and w.size not in old_sizes):
            new.append(Alert(kind="size_back", title=f"Masa jote u kthye: {label}",
                             body=f"Masa {w.size} është sërish në stok."))

        if p.deal_kind == "fake" and old_price and abs(old_price - p.price) > 0.004:
            new.append(Alert(kind="fake_warning", title=f"Kujdes: {label}",
                             body="Dyqani e shfaq si zbritje, por çmimi s'është më i ulët se zakonisht."))

        for a in new:
            a.device_id, a.product_id = device.id, p.id
            session.add(a)
            send_push(device, a.title, a.body, {"product_id": p.id})
        if any(a.kind in ("target", "drop") for a in new):
            w.last_notified_price = p.price
        created.extend(new)
    return created


def broadcast_sale_start(session: Session, store, count: int) -> int:
    """Tell everyone who wants it that a store's season sale has started."""
    title = f"Filluan zbritjet te {store.name}!"
    body = f"{count} produkte sapo u ulën. Shiko cilat janë zbritje reale."
    sent = 0
    devices = session.scalars(select(Device).where(Device.notify_sales.is_not(False))).all()
    for d in devices:
        session.add(Alert(device_id=d.id, product_id=None, kind="sale_start", title=title, body=body))
        if send_push(d, title, body, {"store": store.slug}):
            sent += 1
    session.commit()
    return sent
