# Upwork Portfolio Entry

## Title

Purchase-to-Stock: Oracle APEX Procurement & Inventory App (PL/SQL)

## Role

Oracle APEX / PL/SQL Developer (design, database, business logic, UI)

## Skills

Oracle APEX · Oracle Database · PL/SQL · SQL · Data Modeling · Workflow / Approvals · Inventory Management

## Project description

Purchase-to-Stock is an Oracle APEX application that runs the whole purchasing cycle of a company,
from the first purchase request to stock on the shelf:

**Purchase Request → Multi-level Approval → Purchase Order → Goods Receipt → Stock**

**What the app does**

- Requesters create purchase requests with lines and submit them for approval
- Approvals follow a configurable approval matrix: a manager approves every request,
  and Finance must also approve requests above 1,000
- Finance converts approved requests into purchase orders for a supplier
- Storekeepers receive goods (full or partial) and post the receipt
- Stock balances update automatically, and every change is written to a movement ledger
- A dashboard shows KPIs, purchase orders by month, requests by status and items below reorder level
- Four roles (Requester, Manager, Finance, Storekeeper) plus Admin, each seeing only their own menus and actions

**How it is built**

- All business rules live in PL/SQL packages; the APEX pages only call them.
  This keeps the rules in one place and makes them testable.
- Data integrity is enforced in the database with primary, foreign, unique and check constraints
- Rules enforced: users cannot approve their own requests, levels are approved in order,
  a rejection needs a reason, received quantity can never exceed ordered quantity,
  and stock can never go below zero, even with concurrent users (row locking)
- Central error handling: business errors appear as clear messages, unexpected errors are logged
- Custom authentication against an application users table with salted SHA-256 password hashes
- Reporting views keep dashboard and report SQL out of the pages
- An automated test script runs the full flow, including negative cases (16 checks, all passing)
- Audit columns (created/updated by and on) on every table

**Result**

A complete, role-based procurement workflow that a small or mid-size company could use to control
spending and keep accurate stock, with the business logic fully tested in the database.

## Links

- Live demo: `https://oracleapex.com/ords/r/p2s_dev/purchase-to-stock` (login with the demo users below)
- Source code: https://github.com/abodyassen123456654321-cmyk/apex-purchase-to-stock

Demo users (password `Demo#2026`): `SARA.REQ` (requester), `OMAR.MGR` (manager),
`LINA.FIN` (finance), `KHALED.STORE` (storekeeper).

All data in the demo is fictional.

## Suggested images (in this order)

1. Dashboard (KPI cards + charts)
2. Purchase request with lines and approval history
3. My Approvals page (logged in as OMAR.MGR)
4. Goods receipt page with partial receipt
5. Stock on hand and stock movements
6. Code screenshot: `P2S_PURCHASE` package or the test output `16 passed, 0 failed`
