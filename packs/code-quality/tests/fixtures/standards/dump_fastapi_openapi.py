"""Write the FastAPI example's OpenAPI document (argv[1] = examples/fastapi, argv[2] = output)."""

import json
import sys

sys.dont_write_bytecode = True
sys.path.insert(0, sys.argv[1])

from fastapi import FastAPI  # noqa: E402

import orders_router  # noqa: E402

app = FastAPI(title="Orders API", version="1.0.0")
app.include_router(orders_router.router)
with open(sys.argv[2], "w", encoding="utf-8") as out:
    json.dump(app.openapi(), out, indent=2)
