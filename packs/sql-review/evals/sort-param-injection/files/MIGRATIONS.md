# Migrations

Plain SQL files in `migrations/`, applied in name order by our deploy job with `psql -1 -f <file>`
(each file in one transaction). A file whose first line is `-- no-transaction` is applied without `-1`.
