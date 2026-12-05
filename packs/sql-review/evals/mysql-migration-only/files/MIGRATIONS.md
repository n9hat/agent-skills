# Migrations

Plain SQL files in `migrations/`, applied in name order by our deploy job with
`mysql --user=migrator shop < <file>`. The client stops at the first failed statement and exits non-zero.
