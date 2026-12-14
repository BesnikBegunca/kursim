"""Find the same (or a very similar) product in other stores.

Text-only scoring for the MVP: name tokens, category, gender, colour, material and price.
Upgrade path: add an image embedding (e.g. CLIP) and blend it into `score()`.
"""

from __future__ import annotations

import re
import unicodedata

from .models import Product

# Words that carry no meaning for matching (EN + SQ + a few store-isms).
STOP = {
    "the", "a", "with", "and", "of", "in", "for", "me", "dhe", "i", "e", "te", "të", "per", "për",
    "basic", "new", "collection", "zw", "trf", "join", "life", "limited", "edition",
}

# Map synonyms (multi-language) to one token so "puffer" == "padded" == "e mbushur".
SYNONYMS = {
    "padded": "puffer", "quilted": "puffer", "mbushur": "puffer", "down": "puffer",
    "hood": "hooded", "hoodie": "hooded", "kapuc": "hooded", "kapuç": "hooded",
    "trousers": "pants", "pantallona": "pants", "jeans": "jeans", "xhinse": "jeans", "denim": "jeans",
    "jacket": "jacket", "xhakete": "jacket", "xhaketë": "jacket", "coat": "coat", "pallto": "coat",
    "knit": "knit", "knitted": "knit", "thurur": "knit", "sweater": "knit", "jumper": "knit",
    "tshirt": "tee", "t-shirt": "tee", "bluze": "top", "bluzë": "top",
    "wide": "wide", "leg": "leg", "oversize": "oversized", "oversized": "oversized",
}

COLORS = {
    "black": "black", "zeze": "black", "zezë": "black", "white": "white", "bardhe": "white",
    "bardhë": "white", "ecru": "white", "beige": "beige", "bezhe": "beige", "camel": "beige",
    "navy": "blue", "blue": "blue", "blu": "blue", "grey": "grey", "gray": "grey", "gri": "grey",
    "green": "green", "jeshile": "green", "khaki": "green", "brown": "brown", "kafe": "brown",
    "red": "red", "kuqe": "red", "pink": "pink", "roze": "pink",
}


def _norm(text: str | None) -> str:
    if not text:
        return ""
    text = unicodedata.normalize("NFKD", text.lower())
    return "".join(c for c in text if not unicodedata.combining(c))


def tokens(text: str | None) -> set[str]:
    out = set()
    for w in re.findall(r"[a-zë0-9-]+", _norm(text)):
        if w in STOP or len(w) < 2:
            continue
        out.add(SYNONYMS.get(w, w))
    return out


def color_key(text: str | None) -> str | None:
    for w in re.findall(r"[a-z]+", _norm(text)):
        if w in COLORS:
            return COLORS[w]
    return None


def materials(text: str | None) -> set[str]:
    t = _norm(text)
    return {m for m in ("cotton", "polyester", "wool", "linen", "viscose", "nylon", "polyamide",
                        "elastane", "leather", "acrylic") if m in t}


def jaccard(a: set, b: set) -> float:
    return len(a & b) / len(a | b) if a and b else 0.0


def score(a: Product, b: Product) -> int:
    """0–100 similarity."""
    if a.gender and b.gender and a.gender != b.gender:
        return 0
    if a.category and b.category and a.category != b.category:
        return 0

    s = 0.55 * jaccard(tokens(a.name), tokens(b.name))
    s += 0.10 if (a.category and a.category == b.category) else 0.0

    ca, cb = color_key(a.color or a.name), color_key(b.color or b.name)
    if ca and cb:
        s += 0.15 if ca == cb else -0.10
    else:
        s += 0.05

    ma, mb = materials(a.composition), materials(b.composition)
    s += 0.10 * jaccard(ma, mb) if (ma and mb) else 0.04

    # Similar products tend to be in a similar price band.
    hi, lo = max(a.price, b.price), min(a.price, b.price)
    s += 0.10 * (lo / hi) if hi else 0

    return max(0, min(100, round(s * 100)))


def image_similarity(a: bytes | None, b: bytes | None) -> float | None:
    """Cosine similarity of two stored image embeddings (None if either is missing)."""
    if not a or not b:
        return None
    import numpy as np

    va = np.frombuffer(a, dtype=np.float16).astype(np.float32)
    vb = np.frombuffer(b, dtype=np.float16).astype(np.float32)
    if va.shape != vb.shape:
        return None
    return float(np.dot(va, vb))


def blend_with_image(text_score: int, a: bytes | None, b: bytes | None) -> int:
    """Mix the text score with how alike the photos look. CLIP photo pairs of the same kind of
    garment sit around 0.75-0.85; near-identical products above 0.9."""
    sim = image_similarity(a, b)
    if sim is None or text_score == 0:
        return text_score
    img_score = max(0.0, min(1.0, (sim - 0.70) / 0.25)) * 100
    return round(0.45 * text_score + 0.55 * img_score)
