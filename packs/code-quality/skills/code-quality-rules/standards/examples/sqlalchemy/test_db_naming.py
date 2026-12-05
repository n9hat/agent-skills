# code-quality standards 1.0.0 · example
"""Naming test (DB-NAME); in a project, import its models package, not ``models``."""

import re

import pytest
from sqlalchemy import Table

from base import Base
from models import Customer, Order

MODELS = (Customer, Order)
MAX_NAME = 63  # Postgres silently truncates longer names; MySQL allows 64
PLURAL_EXCEPTIONS: set[str] = set()  # irregular plurals the team accepts
SNAKE = re.compile(r"^[a-z][a-z0-9]*(_[a-z0-9]+)*$")
PREFIX = {
    "PrimaryKeyConstraint": "pk",
    "ForeignKeyConstraint": "fk",
    "UniqueConstraint": "uq",
    "CheckConstraint": "ck",
}


def table_name(table: Table) -> str:
    return table.name


TABLES = sorted(Base.metadata.tables.values(), key=table_name)


def problems(table: Table) -> list[str]:
    found = [
        f"column {c.name} is not snake_case"
        for c in table.columns
        if not SNAKE.match(c.name)
    ]
    plural = table.name.endswith("s") or table.name in PLURAL_EXCEPTIONS
    if not SNAKE.match(table.name) or not plural:
        found.append(f"table {table.name} is not plural snake_case")
    named = [(PREFIX[type(c).__name__], str(c.name)) for c in table.constraints]
    named += [("ix", str(i.name)) for i in table.indexes]
    for prefix, name in named:
        if not name.startswith(f"{prefix}_{table.name}"):
            found.append(
                f"{name} was typed by hand: expected {prefix}_{table.name}_..."
            )
        if len(name) > MAX_NAME:
            found.append(f"{name} is longer than {MAX_NAME} characters")
    return found


def test_every_model_has_a_table() -> None:
    assert {model.__tablename__ for model in MODELS} <= set(Base.metadata.tables)


@pytest.mark.parametrize("table", TABLES, ids=table_name)
def test_names_follow_the_convention(table: Table) -> None:
    found = problems(table)
    if found:
        pytest.fail("\n".join(found), pytrace=False)  # every problem, untruncated
