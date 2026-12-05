# Change: customer dashboard card

Adds `app/customers.py`. `recent_customers_with_totals` backs the "Customers" card that every
dashboard page load requests; `find_user_by_email` is used by login and team invites.
No migration in this change; the schema is `migrations/001_init.sql`.

Production today: about 2 million users across 300 tenants (the largest tenant has about 400k),
about 60 million orders, peak around 150 dashboard loads per second.
