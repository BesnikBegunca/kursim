"""CLI:  python -m app.jobs scrape [store_slug]

Use it as a Railway cron service (e.g. every 6 hours) or locally.
"""

import json
import logging
import sys

from .db import init_db
from .ingest import run_all


def main() -> None:
    logging.basicConfig(level=logging.INFO, format="%(asctime)s %(name)s %(message)s")
    init_db()
    if len(sys.argv) >= 2 and sys.argv[1] == "scrape":
        print(json.dumps(run_all(sys.argv[2] if len(sys.argv) > 2 else None), indent=2))
    else:
        print(__doc__)


if __name__ == "__main__":
    main()
