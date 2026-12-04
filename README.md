# Gift Exchange Draw

A one-page app for our Christmas gift exchange.

- **Draw:** each person finds their name, types their fruit code, sees who they're giving a gift to, and adds a 3-item wishlist.
- **Admin:** passcode-protected. Add or remove names, draw or redraw, see everyone's codes, unlock anyone who typed a wrong code too often.

Data lives in Supabase. `supabase/setup.sql` creates the tables and functions; paste it into the Supabase SQL Editor and run it once. The tables can't be read directly with the public key; the page only calls the `gx_*` functions.
