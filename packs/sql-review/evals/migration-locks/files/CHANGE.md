# Change: order regions and reporting

Adds `migrations/014_orders_region_and_state.sql` and updates `app/orders.py` to match.

Production: `orders` has about 80 million rows and takes about 400 writes per second at peak.
Deploys are rolling: the migration job runs first, then pods are replaced over about 10 minutes,
so old and new pods serve traffic together during that time.
