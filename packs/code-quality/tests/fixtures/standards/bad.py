"""Breaks the Python preset on purpose: too many arguments, no docstring, f-string in a log call."""

import logging

logger = logging.getLogger(__name__)


def make(a, b, c, d, e, f):
    logger.info(f"made {a}")
    return a + b + c + d + e + f
