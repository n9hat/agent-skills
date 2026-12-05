# Sourced by run.sh when CQ_TOOLS points at a folder with py/bin/{ruff,pyright,python,sqlfluff}
# and node/node_modules (eslint and its plugins, prettier, typescript, vitest, spectral, and the
# libraries the examples import). Runs every example and preset through the real tools, and checks
# that each preset also catches violations. Uses run.sh's check/has/lacks, WORK, PACK and STD.
#
# Building CQ_TOOLS in a throwaway folder T (as used for the Linux run, where every check passed):
#   python3 -m venv "$T/py" && "$T/py/bin/pip" install ruff==0.17.6 pyright==1.1.414 \
#     sqlfluff==4.5.0 pytest==9.2.0 fastapi==0.165.0 httpx==0.28.1 alembic==1.20.1 sqlalchemy
#   mkdir -p "$T/node" && cd "$T/node" && npm init -y && npm install eslint@9 @eslint/js@9 \
#     typescript-eslint prettier typescript vitest jsdom globals @stoplight/spectral-cli squawk-cli \
#     eslint-plugin-react eslint-plugin-react-hooks eslint-plugin-jsx-a11y eslint-plugin-n \
#     eslint-plugin-jsdoc eslint-plugin-tsdoc express pino zod @asteasolutions/zod-to-openapi \
#     @nestjs/common @nestjs/core @nestjs/swagger class-validator class-transformer \
#     reflect-metadata rxjs typeorm react react-dom @testing-library/react @testing-library/dom \
#     @types/node @types/jest @types/express @types/react @types/react-dom

PYT="$CQ_TOOLS/py/bin"
NODE="$CQ_TOOLS/node"
FIX="$PACK/tests/fixtures/standards"
BIN="$NODE/node_modules/.bin"

# --- Python: each example folder as a small project with the preset as its pyproject.toml ---
py_project() { local p="$WORK/pyex/$1"; mkdir -p "$p"; cp "$STD/examples/$1/"*.py "$p/"; cp "$STD/presets/python/pyproject.toml" "$p/"; echo "$p"; }
for d in python fastapi sqlalchemy; do
  p="$(py_project "$d")"
  check "ruff check passes on examples/$d with the preset" bash -c 'cd "$1" && "$2" check --no-cache .' _ "$p" "$PYT/ruff"
  check "ruff format --check passes on examples/$d" bash -c 'cd "$1" && "$2" format --check --no-cache .' _ "$p" "$PYT/ruff"
  check "pyright strict passes on examples/$d" bash -c 'cd "$1" && "$2" --pythonpath "$3" .' _ "$p" "$PYT/pyright" "$PYT/python"
done
check "python example tests pass" bash -c 'cd "$1" && "$2" -B -m pytest -q -p no:cacheprovider .' _ "$WORK/pyex/python" "$PYT/python"
check "sqlalchemy naming test passes on the example models" bash -c 'cd "$1" && "$2" -B -m pytest -q -p no:cacheprovider test_db_naming.py' _ "$WORK/pyex/sqlalchemy" "$PYT/python"

bad="$WORK/naming-bad"; mkdir -p "$bad"; cp "$STD/examples/sqlalchemy/"{base.py,test_db_naming.py} "$bad/"
printf '"""Bad models."""\n\nfrom sqlalchemy import String, UniqueConstraint\nfrom sqlalchemy.orm import Mapped, mapped_column\n\nfrom base import Base\n\n\nclass Customer(Base):\n    """A customer."""\n\n    __tablename__ = "customer"\n    __table_args__ = (UniqueConstraint("email", name="email_unique"),)\n\n    id: Mapped[int] = mapped_column(primary_key=True)\n    email: Mapped[str] = mapped_column(String(320))\n\n\nclass Order(Base):\n    """An order."""\n\n    __tablename__ = "orders_with_a_name_long_enough_to_push_its_generated_index_over"\n\n    id: Mapped[int] = mapped_column(primary_key=True)\n    customerEmail: Mapped[str] = mapped_column(String(320), index=True)\n' > "$bad/models.py"
out="$(cd "$bad" && "$PYT/python" -B -m pytest -q -p no:cacheprovider test_db_naming.py 2>&1)"
check "naming test fails on a singular table name" grep -qF "table customer is not plural" <<<"$out"
check "naming test fails on a camelCase column" grep -qF "customerEmail" <<<"$out"
check "naming test fails on a hand-typed constraint name" grep -qF "email_unique" <<<"$out"
check "naming test fails on a name over 63 characters" grep -qE 'longer than 63' <<<"$out"

p="$WORK/pybad"; mkdir -p "$p"; cp "$FIX/bad.py" "$STD/presets/python/pyproject.toml" "$p/"
out="$(cd "$p" && "$PYT/ruff" check --no-cache . 2>&1)"
check "python preset flags more than 5 arguments" has "$out" "PLR0913"
check "python preset flags a public function with no docstring" has "$out" "D103"
check "python preset flags an f-string in a log call" has "$out" "G004"

# --- TypeScript: tsc, ESLint (preset) and Prettier on each example folder; then their tests ---
check "typescript examples pass tsc, eslint and prettier" bash "$FIX/ts-examples.sh" "$STD" "$NODE" "$WORK/tsex"
check "typescript example tests pass" bash -c 'cd "$1/typescript" && "$2" run --globals --reporter=dot src' _ "$WORK/tsex" "$BIN/vitest"
check "typeorm naming strategy tests pass" bash -c 'cd "$1/typeorm" && "$2" run --globals --reporter=dot src' _ "$WORK/tsex" "$BIN/vitest"
check "react example tests pass" bash -c 'cd "$1/react" && "$2" run --reporter=dot web' _ "$WORK/tsex" "$BIN/vitest"
cp "$FIX/express-smoke.spec.ts" "$WORK/tsex/express/"
check "express example works in a real Express 5 app" bash -c 'cd "$1/express" && OPENAPI_OUT="$3" "$2" run --reporter=dot express-smoke.spec.ts' _ "$WORK/tsex" "$BIN/vitest" "$WORK/express-openapi.json"

cp "$FIX/bad.ts" "$WORK/tsex/typescript/src/bad.ts"
out="$(cd "$WORK/tsex/typescript" && "$BIN/eslint" src/bad.ts 2>&1)"
check "typescript preset flags more than 5 parameters" has "$out" "max-params"
check "typescript preset flags a name outside the convention" has "$out" "naming-convention"
check "typescript preset flags console logging" has "$out" "no-console"
check "typescript preset flags an export with no TSDoc" has "$out" "jsdoc/require-jsdoc"

# --- OpenAPI: generated documents pass the ruleset; a spec without a 4xx fails it ---
"$PYT/python" -B "$FIX/dump_fastapi_openapi.py" "$STD/examples/fastapi" "$WORK/fastapi-openapi.json"
for f in fastapi express; do
  check "spectral finds no errors in the $f example's OpenAPI document" "$BIN/spectral" lint --ruleset "$STD/presets/openapi/.spectral.yaml" "$WORK/$f-openapi.json"
done
out="$("$BIN/spectral" lint --ruleset "$STD/presets/openapi/.spectral.yaml" "$FIX/no-4xx.json" 2>&1)"; code=$?
check "spectral rule fails an operation with no 4xx response" test "$code" -ne 0
check "spectral names the 4xx rule" has "$out" "operation-documents-a-client-error"

# --- SQL style ---
check "sqlfluff passes well-formed SQL with the preset" "$PYT/sqlfluff" lint --config "$STD/presets/sql/.sqlfluff" "$FIX/good.sql"
out="$("$PYT/sqlfluff" lint --config "$STD/presets/sql/.sqlfluff" "$FIX/bad.sql" 2>&1)"
check "sqlfluff preset flags lower-case keywords" has "$out" "CP01"
check "sqlfluff preset flags an implicit table alias" has "$out" "AL01"
