---
name: Scoutly AI travel packages
description: Rules for packages Scoutly AI proposes in chat and confirms in one checkout.
---

Scoutly AI builds packages only from the partner inventory its search tools return in the same reply; propose_package rejects any other ref, and every price and total is calculated on the server with the booking price rules (never by the model or the app). A package holds only the services the user asked for (any subset of flight, hotel, car, visa).

**Why:** the model must not invent options or prices, and the traveler must never be charged a price they did not see.

**How to apply:** keep pricing in ApiController's quote helpers shared by the tools, /packages/quote and /packages/confirm. The app re-quotes before payment and asks again on PACKAGE_PRICE_CHANGED. The visa item is only a "requested" Libyan visa assistance request (no document, no approval, fee only from package.visa.libya.fee). Package confirmation is all or nothing, idempotent per package_id, and paid once through the simulator.
