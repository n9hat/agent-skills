# Change: device event history

Adds `app/events.py` (event history panel, paged, newest first) and
`migrations/022_events_device_time.sql` for its index.

Production: about 300 million events, up to about 2 million for the busiest device,
around 50 history page loads per second at peak.
