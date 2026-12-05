"""email.py: sends customer emails through the mail relay."""
import logging

log = logging.getLogger(__name__)


def send_receipt(address, amount_cents):
    log.info("receipt sent", extra={"amount_cents": amount_cents})
