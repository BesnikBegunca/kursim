"""Tiny additive migrations: create_all() makes new tables but never new columns."""

from __future__ import annotations

import logging

from sqlalchemy import inspect, text

from .db import engine

log = logging.getLogger("kursim.migrations")

# table -> {column: SQL type (Postgres / SQLite compatible)}
COLUMNS = {
    "stores": {"sale_announced_at": "TIMESTAMP"},
    "products": {"images": "JSON", "sale_since": "TIMESTAMP", "embedding": "BYTEA"},
    "devices": {"platform": "VARCHAR(10)", "notify_sales": "BOOLEAN DEFAULT TRUE"},
}


def run() -> None:
    insp = inspect(engine)
    is_sqlite = engine.dialect.name == "sqlite"
    with engine.begin() as conn:
        for table, cols in COLUMNS.items():
            if not insp.has_table(table):
                continue
            existing = {c["name"] for c in insp.get_columns(table)}
            for col, typ in cols.items():
                if col in existing:
                    continue
                if is_sqlite:
                    typ = typ.replace("BYTEA", "BLOB").replace("TRUE", "1")
                conn.execute(text(f"ALTER TABLE {table} ADD COLUMN {col} {typ}"))
                log.info("added column %s.%s", table, col)
        # alerts.product_id may be empty for store-wide "sale started" alerts
        if not is_sqlite and insp.has_table("alerts"):
            conn.execute(text("ALTER TABLE alerts ALTER COLUMN product_id DROP NOT NULL"))
