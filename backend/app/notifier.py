"""Push notifications through Firebase Cloud Messaging (optional).

Without FIREBASE_CREDENTIALS alerts are still stored and the app shows them in "Njoftimet".
"""

from __future__ import annotations

import logging

from .config import settings

log = logging.getLogger("kursim.push")
_app = None


def _firebase():
    global _app
    if _app is None and settings.firebase_credentials:
        import firebase_admin
        from firebase_admin import credentials

        _app = firebase_admin.initialize_app(credentials.Certificate(settings.firebase_credentials))
    return _app


def send_push(token: str | None, title: str, body: str, data: dict | None = None) -> bool:
    if not token or not _firebase():
        return False
    from firebase_admin import messaging

    try:
        messaging.send(messaging.Message(
            token=token,
            notification=messaging.Notification(title=title, body=body),
            data=data or {},
        ))
        return True
    except Exception as e:  # invalid/expired token etc.
        log.warning("push failed: %s", e)
        return False
