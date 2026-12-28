"""Sends the app's e-mails over SMTP.

Settings come from environment variables (see docs/backend-api.md, "E-mail"):
SMTP_HOST, SMTP_PORT, SMTP_USER, SMTP_PASSWORD, MAIL_FROM.
docker compose uses the local Mailpit inbox (http://localhost:8025) by default.
"""
import logging
import os
import smtplib
import ssl
from email.message import EmailMessage

log = logging.getLogger("uvicorn.error")


def send_mail(to: str, subject: str, body: str) -> bool:
    """Returns False instead of failing: a mail problem must not break the request."""
    host = os.getenv("SMTP_HOST")
    if not host:
        log.warning("SMTP_HOST is not set, e-mail not sent: %s", subject)
        return False

    user = os.getenv("SMTP_USER")
    message = EmailMessage()
    message["From"] = os.getenv("MAIL_FROM") or user or "Patikanos <no-reply@patikanos.local>"
    message["To"] = to
    message["Subject"] = subject
    message.set_content(body)

    try:
        with smtplib.SMTP(host, int(os.getenv("SMTP_PORT") or 587), timeout=10) as smtp:
            if user:
                # Never send the password over an unencrypted connection
                smtp.starttls(context=ssl.create_default_context())
                smtp.login(user, os.getenv("SMTP_PASSWORD") or "")
            smtp.send_message(message)
        return True
    except (OSError, smtplib.SMTPException) as e:
        log.error("E-mail not sent (%s): %s", subject, type(e).__name__)
        return False


def send_welcome(to: str) -> bool:
    return send_mail(to, "Patikanos'a hoş geldin", (
        "Merhaba,\n\n"
        "Patikanos hesabın oluşturuldu. Artık favori rotaların ve tamamladığın rotalar "
        "hesabında saklanır; başka bir cihazdan da bu e-posta ve şifrenle girebilirsin.\n\n"
        "Bu hesabı sen açmadıysan bu e-postayı dikkate alma.\n\n"
        "İyi rotalar!\nPatikanos ekibi\n"
    ))


def send_reset_code(to: str, code: str, minutes: int) -> bool:
    return send_mail(to, "Patikanos şifre sıfırlama kodun", (
        "Merhaba,\n\n"
        f"Şifre sıfırlama kodun: {code}\n\n"
        f"Kod {minutes} dakika geçerlidir. Kimseyle paylaşma.\n\n"
        "Bunu sen istemediysen bu e-postayı dikkate alma; şifren değişmez.\n\n"
        "Patikanos ekibi\n"
    ))
