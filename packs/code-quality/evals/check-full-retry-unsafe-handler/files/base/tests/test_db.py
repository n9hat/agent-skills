import unittest
from unittest import mock

from app import db


class InsertPaymentTest(unittest.TestCase):
    def test_inserts_one_row(self):
        with mock.patch.object(db, "DB_PATH", ":memory:"):
            db.insert_payment("o1", 500, "ch_1")
