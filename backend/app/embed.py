"""Compute image embeddings (CLIP) for products that don't have one yet.

Run as its own process after each scrape:  python -m app.embed
Uses a small ONNX CLIP model (fastembed) on CPU; the memory is freed when the process ends.
"""

from __future__ import annotations

import io
import logging
import sys
from concurrent.futures import ThreadPoolExecutor

import numpy as np
from sqlalchemy import select

from .config import settings
from .db import SessionLocal, init_db
from .models import Product

log = logging.getLogger("kursim.embed")
MODEL = "Qdrant/clip-ViT-B-32-vision"


def to_bytes(vec: np.ndarray) -> bytes:
    v = vec.astype(np.float32)
    v /= (np.linalg.norm(v) or 1.0)
    return v.astype(np.float16).tobytes()


def from_bytes(b: bytes) -> np.ndarray:
    return np.frombuffer(b, dtype=np.float16).astype(np.float32)


def _download(url: str):
    import httpx
    from PIL import Image

    try:
        u = url.replace("w=750", "w=300").replace("wid=750", "wid=300")
        r = httpx.get(u, timeout=20, follow_redirects=True,
                      headers={"User-Agent": "Mozilla/5.0 (KursimBot image matcher)"})
        r.raise_for_status()
        img = Image.open(io.BytesIO(r.content)).convert("RGB")
        img.thumbnail((256, 256))
        return img
    except Exception:
        return None


def main() -> int:
    logging.basicConfig(level=logging.INFO, format="%(asctime)s %(levelname)s %(name)s: %(message)s")
    init_db()
    try:
        from fastembed import ImageEmbedding
    except ImportError:
        log.warning("fastembed not installed; skipping visual matching")
        return 0
    model = ImageEmbedding(MODEL, threads=2, cache_dir="/tmp/fastembed")
    done = 0
    with SessionLocal() as session:
        rows = session.scalars(
            select(Product).where(Product.active, Product.embedding.is_(None), Product.image_url.is_not(None))
            .order_by(Product.first_seen.desc()).limit(settings.embed_batch_limit)
        ).all()
        log.info("embedding %d products", len(rows))
        for i in range(0, len(rows), 64):
            chunk = rows[i:i + 64]
            with ThreadPoolExecutor(8) as pool:
                imgs = list(pool.map(lambda p: _download(p.image_url), chunk))
            pairs = [(p, im) for p, im in zip(chunk, imgs) if im is not None]
            if not pairs:
                continue
            vecs = list(model.embed([im for _, im in pairs], batch_size=32))
            for (p, _), v in zip(pairs, vecs):
                p.embedding = to_bytes(np.asarray(v))
                done += 1
            session.commit()
            if (i // 64) % 10 == 0:
                log.info("embedded %d / %d", done, len(rows))
    log.info("embedding finished: %d products", done)
    return 0


if __name__ == "__main__":
    sys.exit(main())
