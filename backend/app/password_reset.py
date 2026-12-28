"""Forgotten password: a 6-digit code by e-mail, then a new password."""
import secrets
from datetime import datetime, timedelta, timezone

from sqlalchemy import delete, select
from sqlalchemy.orm import Session

from app.auth import hash_password, verify_password
from app.db import SessionLocal
from app.mailer import send_reset_code
from app.models import LoginToken, ResetCode, User

CODE_MINUTES = 15
MAX_ATTEMPTS = 5
RESEND_SECONDS = 60  # one mail per account per minute


def _now() -> datetime:
    return datetime.now(timezone.utc).replace(tzinfo=None)


def send_code(user_id: int) -> None:
    """Runs after the response is sent, so the answer does not show whether an account exists."""
    with SessionLocal() as db:
        # The lock on the user keeps two simultaneous requests from sending two codes
        user = db.scalar(select(User).where(User.id == user_id).with_for_update())
        if user is None:
            return
        row = db.get(ResetCode, user_id)
        if row and _now() - row.created_at < timedelta(seconds=RESEND_SECONDS):
            return
        code = f"{secrets.randbelow(10**6):06d}"
        if row is None:
            row = ResetCode(user_id=user_id)
            db.add(row)
        row.code_hash = hash_password(code)
        row.created_at = _now()
        row.attempts = 0
        email = user.email
        db.commit()
    send_reset_code(email, code, CODE_MINUTES)


def use_code(user: User | None, code: str, new_password: str, db: Session) -> bool:
    """Changes the password if the code is right. Signs the user out on every device."""
    row = None
    if user is not None:
        row = db.scalar(select(ResetCode).where(ResetCode.user_id == user.id).with_for_update())
    usable = (row is not None and row.attempts < MAX_ATTEMPTS
              and _now() - row.created_at < timedelta(minutes=CODE_MINUTES))
    if usable:
        row.attempts += 1
    if not verify_password(code, row.code_hash if usable else None):
        db.commit()  # keep the attempt count
        return False
    user.password_hash = hash_password(new_password)
    db.delete(row)
    db.execute(delete(LoginToken).where(LoginToken.user_id == user.id))
    db.commit()
    return True
