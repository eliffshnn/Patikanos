"""Passwords and sign-in tokens.

- Passwords are stored as a salted scrypt hash, never as text.
- Signing in creates a random token. The app sends it as "Authorization: Bearer ...";
  the database keeps only its SHA-256 hash, so a leaked table cannot be used to sign in.
"""
import hashlib
import hmac
import secrets
from typing import Annotated

from fastapi import Depends, Header, HTTPException
from sqlalchemy.orm import Session

from app.db import get_db
from app.models import LoginToken, User

_N, _R, _P = 2**14, 8, 1  # scrypt cost: about 16 MB and tens of milliseconds per check


def _scrypt(password: str, salt: bytes) -> bytes:
    return hashlib.scrypt(password.encode(), salt=salt, n=_N, r=_R, p=_P)


def hash_password(password: str) -> str:
    salt = secrets.token_bytes(16)
    return f"{salt.hex()}${_scrypt(password, salt).hex()}"


# Checked when there is no such account, so both cases take equally long
_DUMMY_HASH = hash_password(secrets.token_hex(16))


def verify_password(password: str, stored: str | None) -> bool:
    salt, digest = (stored or _DUMMY_HASH).split("$")
    matches = hmac.compare_digest(_scrypt(password, bytes.fromhex(salt)), bytes.fromhex(digest))
    return matches and stored is not None


def _token_hash(token: str) -> str:
    return hashlib.sha256(token.encode()).hexdigest()


def create_token(user: User, db: Session) -> str:
    token = secrets.token_urlsafe(32)
    db.add(LoginToken(token_hash=_token_hash(token), user_id=user.id))
    db.commit()
    return token


def current_token(
    authorization: Annotated[str | None, Header()] = None,
    db: Session = Depends(get_db),
) -> LoginToken:
    scheme, _, token = (authorization or "").partition(" ")
    row = db.get(LoginToken, _token_hash(token)) if scheme.lower() == "bearer" and token else None
    if row is None:
        raise HTTPException(status_code=401, detail="Not signed in",
                            headers={"WWW-Authenticate": "Bearer"})
    return row


def require_owner(user_id: int, token: Annotated[LoginToken, Depends(current_token)]) -> None:
    """For /users/{user_id}/...: only the signed-in user may use their own data."""
    if token.user_id != user_id:
        raise HTTPException(status_code=403, detail="Not your account")
