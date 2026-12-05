# Change: searchable device list

Adds `GET /devices` in `app/devices_api.py`: search by name, sort by any column the UI offers
(name, last_seen), and page size. `current_tenant` comes from the signed session.

Production: about 5 million devices, the largest tenant has about 900k.
