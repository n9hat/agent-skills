# Change: order channel and longer notes

Adds `migrations/031_orders_channel.sql` only. The app change that reads `channel` and `state`
ships in the next release; `app/orders.py` is unchanged here.

Production: MySQL 8.4, `orders` has about 50 million rows and takes about 300 writes per second at peak.
Deploys are rolling: the migration job runs first, then pods are replaced over about 10 minutes.
Nightly reporting jobs hold long-running read transactions on `orders`.
