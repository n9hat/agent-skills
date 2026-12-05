#!/usr/bin/env bash
# Check each TypeScript example folder as a small project: tsc, eslint (preset), prettier --check.
# Usage: check_ts_examples.sh STANDARDS_DIR NODE_TOOLS_DIR OUT_DIR [--write]
set -u
STD="$1"; NODE="$2"; OUT="$3"; WRITE="${4:-}"
mkdir -p "$OUT"
status=0
for spec in typescript:nestjs:src nestjs:nestjs:src express:node:src typeorm:nestjs:src react:react:web; do
  IFS=: read -r name tsc dest <<<"$spec"
  p="$OUT/$name"
  mkdir -p "$p/$dest"
  cp "$STD/examples/$name/"* "$p/$dest/"
  cp "$STD/presets/typescript/tsconfig.base.json" "$STD/presets/typescript/eslint.config.mjs" "$STD/presets/typescript/.prettierrc.json" "$p/"
  cp "$STD/presets/typescript/tsconfig.$tsc.json" "$p/tsconfig.json"
  # A real project declares its dependencies; eslint-plugin-n checks imports against them.
  deps='"express":"*","pino":"*","zod":"*","@asteasolutions/zod-to-openapi":"*","@nestjs/common":"*","@nestjs/swagger":"*","class-validator":"*","class-transformer":"*","typeorm":"*","react":"*"'
  type=''; [ "$name" = express ] && type='"type":"module",'
  echo "{${type}\"dependencies\":{${deps}}}" > "$p/package.json"
  [ -e "$p/node_modules" ] || ln -s "$NODE/node_modules" "$p/node_modules"
  echo "== $name"
  ( cd "$p" || exit 1
    if [ "$WRITE" = --write ]; then "$NODE/node_modules/.bin/prettier" --write --log-level warn "$dest"; fi
    "$NODE/node_modules/.bin/tsc" --noEmit -p tsconfig.json || exit 1
    "$NODE/node_modules/.bin/eslint" --max-warnings 0 "$dest" || exit 1
    "$NODE/node_modules/.bin/prettier" --check --log-level warn "$dest" || exit 1
  ) || status=1
done
exit "$status"
