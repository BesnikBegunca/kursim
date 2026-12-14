"""Push notifications.

iOS: straight to Apple (APNs) with a token-based .p8 key — set APNS_KEY, APNS_KEY_ID, APNS_TEAM_ID.
Android: Firebase Cloud Messaging, if FIREBASE_CREDENTIALS is set.
Without them alerts are still stored and the app shows them in "Njoftimet".
"""

from __future__ import annotations

import logging
import threading
import time

from .config import settings

log = logging.getLogger("kursim.push")

_firebase_app = None
_apns_client = None
_apns_jwt: tuple[float, str] | None = None
_lock = threading.Lock()


class TokenInvalid(Exception):
    """The device token is no longer valid (app deleted / notifications reset)."""


def apns_enabled() -> bool:
    return bool(settings.apns_key and settings.apns_key_id and settings.apns_team_id)


def _apns_token() -> str:
    global _apns_jwt
    import jwt  # PyJWT

    with _lock:
        if _apns_jwt and time.time() - _apns_jwt[0] < 45 * 60:
            return _apns_jwt[1]
        key = settings.apns_key.replace("\\n", "\n").strip()
        token = jwt.encode({"iss": settings.apns_team_id, "iat": int(time.time())}, key,
                           algorithm="ES256", headers={"kid": settings.apns_key_id})
        _apns_jwt = (time.time(), token)
        return token


def _client():
    global _apns_client
    import httpx

    with _lock:
        if _apns_client is None:
            _apns_client = httpx.Client(http2=True, timeout=15)
        return _apns_client


def send_apns(token: str, title: str, body: str, data: dict | None = None) -> bool:
    host = "api.sandbox.push.apple.com" if settings.apns_sandbox else "api.push.apple.com"
    payload = {"aps": {"alert": {"title": title, "body": body}, "sound": "default"}, **(data or {})}
    r = _client().post(
        f"https://{host}/3/device/{token}",
        json=payload,
        headers={
            "authorization": f"bearer {_apns_token()}",
            "apns-topic": settings.apns_topic,
            "apns-push-type": "alert",
            "apns-priority": "10",
        },
    )
    if r.status_code == 200:
        return True
    reason = ""
    try:
        reason = r.json().get("reason", "")
    except Exception:
        pass
    if r.status_code == 410 or reason in ("BadDeviceToken", "Unregistered", "DeviceTokenNotForTopic"):
        raise TokenInvalid(reason)
    log.warning("APNs %s: %s", r.status_code, reason or r.text[:200])
    return False


def _firebase():
    global _firebase_app
    if _firebase_app is None and settings.firebase_credentials:
        import firebase_admin
        from firebase_admin import credentials

        _firebase_app = firebase_admin.initialize_app(credentials.Certificate(settings.firebase_credentials))
    return _firebase_app


def send_push(device, title: str, body: str, data: dict | None = None) -> bool:
    """`device` is a models.Device. Clears its token when Apple says it is dead."""
    token = getattr(device, "push_token", None)
    if not token:
        return False
    try:
        if (device.platform or "ios") == "ios":
            if not apns_enabled():
                return False
            return send_apns(token, title, body, data)
        if not _firebase():
            return False
        from firebase_admin import messaging

        messaging.send(messaging.Message(token=token, notification=messaging.Notification(title=title, body=body),
                                         data={k: str(v) for k, v in (data or {}).items()}))
        return True
    except TokenInvalid:
        device.push_token = None
        return False
    except Exception as e:
        log.warning("push failed: %s", e)
        return False
