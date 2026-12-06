# Purchase-to-Stock (P2S)

An Oracle APEX application that manages the full purchasing cycle, from purchase request to stock on hand.

**Stack:** Oracle APEX 26.2 · Oracle Database · SQL · PL/SQL

**Live demo:** _coming soon_ (demo users below, password `Demo#2026`)

## Business flow

```
Purchase Request → Approvals (by amount) → Purchase Order → Goods Receipt → Stock
```

| Step | Who | What happens |
|---|---|---|
| Purchase Request | Requester | Creates a request with lines and submits it |
| Approval | Manager / Finance | Approves level by level, based on the request total |
| Purchase Order | Finance | Converts the approved request to a PO for a supplier |
| Goods Receipt | Storekeeper | Receives full or partial quantities and posts the receipt |
| Inventory | System | Updates stock balance and writes a movement record |

## Business rules

- Only DRAFT requests can be edited, and only by their requester
- Approval levels come from a configurable approval matrix (e.g. Finance approval above 1,000)
- Levels are approved in order, each by its own role
- Users cannot approve or reject their own requests
- A rejection always requires a reason
- Received quantity can never exceed the ordered quantity
- Stock can never go below zero, even with concurrent users (row locking)
- Every stock change is recorded in a movement ledger

## Technical design

- **Data integrity in the database:** primary, foreign, unique and check constraints
- **Business logic in PL/SQL packages:** APEX pages only call the packages
  - `P2S_PURCHASE`: requests, approvals, purchase orders, goods receipts
  - `P2S_STOCK`: the only code that changes stock
  - `P2S_APP`: current user, roles and permission checks
  - `P2S_ERR`: error logging and APEX error handling function
- **Error handling:** business errors return clear messages; unexpected errors are logged
- **Audit columns** on every table (created / updated by and on)
- **Automated test** for the full flow, including negative cases
- **Reporting views** (`P2S_V_*`) keep report and dashboard SQL out of the pages
- **Custom login** (`P2S_AUTH`) against `P2S_USERS` with salted SHA-256 password hashes

## Data model

| Area | Tables |
|---|---|
| Master data | `P2S_USERS`, `P2S_SUPPLIERS`, `P2S_WAREHOUSES`, `P2S_ITEMS`, `P2S_APPROVAL_RULES` |
| Purchasing | `P2S_PR_HEADERS`, `P2S_PR_LINES`, `P2S_PR_APPROVALS`, `P2S_PO_HEADERS`, `P2S_PO_LINES` |
| Receiving | `P2S_GRN_HEADERS`, `P2S_GRN_LINES` |
| Inventory | `P2S_STOCK_BALANCES`, `P2S_STOCK_MOVEMENTS` |
| Logging | `P2S_ERROR_LOG` |
| Views | `P2S_V_PR`, `P2S_V_PENDING_APPROVALS`, `P2S_V_PO`, `P2S_V_GRN`, `P2S_V_STOCK`, `P2S_V_MOVEMENTS`, `P2S_V_KPI`, ... |

## Application pages

| Page | What it does | Who |
|---|---|---|
| 1 Dashboard | KPI cards, purchase orders by month, requests by status, items below reorder level | Everyone |
| 10 / 11 / 12 Purchase Requests | List, request header + lines, add/delete lines, submit, cancel, approval history | Requester |
| 20 / 21 My Approvals | Pending approvals for the user's role, approve or reject with comments | Manager, Finance |
| 30 / 31 / 32 Purchase Orders | List, create PO from an approved request, PO details with lines and receipts | Finance |
| 40 / 41 Goods Receipts | Receive full or partial quantities, post the receipt | Storekeeper |
| 50 / 51 / 52 Inventory | Stock on hand, movement ledger, stock adjustment | Storekeeper |
| 60-70 Administration | Users, suppliers, warehouses, items, approval rules, error log | Admin |

Menus and buttons are shown by role (APEX authorization schemes that call `P2S_APP.HAS_ROLE`),
and every button calls a PL/SQL package procedure: pages never write to the transaction tables directly.

## Project structure

```
01-09_*.sql          database scripts (tables, seed data, packages, views, login, demo data)
install_all.sql      01-05 + 07-09 in one file
06_test_flow.sql     automated end-to-end test (16 checks)
apex/f33075.sql      APEX application export
docs/                APEX build guide, portfolio text
```

## Installation

Quick install: upload and run `install_all.sql` (SQL Workshop > SQL Scripts). It contains scripts 01-05 and 07-09 in the right order.

Or run the scripts one by one, in this order (SQL Workshop > SQL Scripts):

1. `01_tables.sql`
2. `02_seed_data.sql`
3. `03_pkg_core.sql`
4. `04_pkg_stock.sql`
5. `05_pkg_purchase.sql`
6. `07_views.sql`
7. `08_pkg_auth.sql`
8. `09_demo_data.sql` (optional demo transactions for the dashboard)

Then run `06_test_flow.sql` in SQL Commands. Expected result: `16 passed, 0 failed`.

Then import the application: App Builder > Import > `apex/f33075.sql` (reuse the ID or let APEX assign a new one).
The pages follow [docs/APEX_BUILD_GUIDE.md](docs/APEX_BUILD_GUIDE.md).

## Demo users

Password for all demo users: `Demo#2026`

| Username | Role | Can do |
|---|---|---|
| `SARA.REQ` | Requester | Create and submit purchase requests |
| `OMAR.MGR` | Manager | Approval level 1 |
| `LINA.FIN` | Finance | Approval level 2 (above 1,000), create purchase orders |
| `KHALED.STORE` | Storekeeper | Receive goods, adjust stock |

`00_drop_all.sql` removes all P2S objects (development only).

## Status

- [x] Data model
- [x] Business logic packages
- [x] Automated tests
- [x] Reporting views, login package, demo data
- [x] APEX build guide
- [x] APEX pages (`apex/f33075.sql`)
- [x] Dashboard and reports
- [ ] Live demo

All data in this project is fictional.
