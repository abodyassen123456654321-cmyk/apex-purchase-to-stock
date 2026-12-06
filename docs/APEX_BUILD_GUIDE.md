# APEX Build Guide

Step-by-step guide to build the P2S application in Oracle APEX on top of the database scripts.
Every SQL query and PL/SQL block below has been tested against the P2S schema.

**Rule for the whole app:** pages never write to tables directly. Every button calls a package
procedure (`P2S_PURCHASE`, `P2S_STOCK`), and the package checks roles and business rules.

---

## 0. Database

SQL Workshop > SQL Scripts > upload and run, in this order:

| Script | What it does |
|---|---|
| `01_tables.sql` | Tables, constraints, audit triggers |
| `02_seed_data.sql` | Demo users, warehouses, suppliers, items, approval rules |
| `03_pkg_core.sql` | `P2S_ERR`, `P2S_APP` |
| `04_pkg_stock.sql` | `P2S_STOCK` |
| `05_pkg_purchase.sql` | `P2S_PURCHASE` |
| `07_views.sql` | Reporting views (`P2S_V_*`) |
| `08_pkg_auth.sql` | `P2S_AUTH` login package + demo passwords |
| `09_demo_data.sql` | Demo transactions for the dashboard (optional, run once) |

Then run `06_test_flow.sql` in SQL Commands: expected `RESULT: 16 passed, 0 failed`.

Check that nothing is invalid:

```sql
select object_name, object_type from user_objects where status = 'INVALID';
```

---

## 1. Create the application

App Builder > Create > **New Application**

- Name: `Purchase to Stock`
- Appearance: Vita (or Redwood Light)
- Remove the default Home page content; keep only the Home page (it becomes the dashboard)
- Advanced Settings: **Application Icon** of your choice
- Create Application

Then **Shared Components > Application Definition > Security / Error handling**:

- Error Handling Function: `p2s_err.apex_error_handler`

---

## 2. Login (authentication)

Shared Components > Authentication Schemes > Create > Based on a pre-configured scheme

- Name: `P2S Users`
- Scheme Type: **Custom**
- Authentication Function Name: `p2s_auth.authenticate`
- Create, then **Make Current Scheme**

Demo logins (password for all: `Demo#2026`):

| Username | Role |
|---|---|
| `SARA.REQ` | Requester |
| `OMAR.MGR` | Manager |
| `LINA.FIN` | Finance |
| `KHALED.STORE` | Storekeeper |

On the **Login page (9999)** add a Static Content region under the login form, so reviewers can log in:

```html
<p><strong>Demo users</strong> (password <code>Demo#2026</code>)</p>
<ul>
  <li>SARA.REQ: requester</li>
  <li>OMAR.MGR: manager (approval level 1)</li>
  <li>LINA.FIN: finance (approval level 2, purchase orders)</li>
  <li>KHALED.STORE: storekeeper (goods receipt, stock)</li>
</ul>
```

To give yourself an ADMIN login (your workspace user is already ADMIN in `P2S_USERS` after `02_seed_data.sql`):

```sql
begin
    p2s_auth.set_password('YOUR_USERNAME_IN_CAPITALS', 'YourPassword#1');
    commit;
end;
```

---

## 3. Roles (authorization schemes)

Shared Components > Authorization Schemes > Create > From Scratch.
Type: **PL/SQL Function Returning Boolean**, Validation: **Once per session**.

| Name | PL/SQL Function Body | Error message |
|---|---|---|
| `IS_REQUESTER` | `return p2s_app.has_role('REQUESTER');` | Requesters only. |
| `IS_APPROVER` | `return p2s_app.has_role('MANAGER') or p2s_app.has_role('FINANCE');` | Approvers only. |
| `IS_FINANCE` | `return p2s_app.has_role('FINANCE');` | Finance only. |
| `IS_STOREKEEPER` | `return p2s_app.has_role('STOREKEEPER');` | Storekeepers only. |
| `IS_ADMIN` | `return p2s_app.has_role('ADMIN');` | Administrators only. |

`has_role` always returns true for ADMIN, so the admin sees every page.

Shared Components > **Application Items**: create `G_ROLE` (Session State Protection: Restricted).
Shared Components > **Application Computations**: `G_ROLE`, Point: After Authentication, Type: Expression,
`p2s_app.user_role`.

Navigation bar: add an entry with label `&APP_USER. (&G_ROLE.)` so the role is always visible.

---

## 4. Lists of values (Shared Components > List of Values, type SQL Query)

| Name | Query |
|---|---|
| `LOV_WAREHOUSES` | `select warehouse_name d, warehouse_id r from p2s_warehouses where is_active = 'Y' order by 1` |
| `LOV_SUPPLIERS` | `select supplier_name d, supplier_id r from p2s_suppliers where is_active = 'Y' order by 1` |
| `LOV_ITEMS` | `select item_code \|\| ' - ' \|\| item_name \|\| ' (' \|\| uom \|\| ')' d, item_id r from p2s_items where is_active = 'Y' order by 1` |
| `LOV_PR_STATUS` | `select initcap(column_value) d, column_value r from table(sys.odcivarchar2list('DRAFT','SUBMITTED','APPROVED','REJECTED','CONVERTED','CANCELLED'))` |

---

## 5. Pages

Page numbers are suggestions; if you use different numbers, change the item names (`P11_...`) to match.

Every button that runs a package procedure uses a **Process** of type **Execute Code**, with
**Server-side Condition: When Button Pressed** set to that button, and a **Success Message**.
Business errors from the packages appear automatically as clean messages (through `p2s_err.apex_error_handler`).

### Page 1: Dashboard (Home)

**Region 1: "Key figures"**, type **Cards**, source SQL:

```sql
select 'Requests waiting approval' title, to_char(prs_pending)                       value, 'fa-hourglass-half' icon from p2s_v_kpi union all
select 'Approved, waiting for PO',        to_char(prs_ready_for_po),                        'fa-check-circle'          from p2s_v_kpi union all
select 'Open purchase orders',            to_char(pos_open),                                'fa-file-text-o'           from p2s_v_kpi union all
select 'Ordered this month',              to_char(po_amount_this_month, 'FM999G999G990D00'), 'fa-money'                 from p2s_v_kpi union all
select 'Items below reorder level',       to_char(items_below_reorder),                     'fa-exclamation-triangle'  from p2s_v_kpi union all
select 'Stock value',                     to_char(stock_value, 'FM999G999G990D00'),         'fa-cubes'                 from p2s_v_kpi
```

Cards attributes: Title = `VALUE`, Subtitle = `TITLE`, Icon Source = Icon Class Column `ICON`.

**Region 2: "Purchase orders by month"**, type **Chart** (Bar), series source:

```sql
select to_char(order_date, 'YYYY-MM') month,
       sum(total_amount)             amount
  from p2s_po_headers
 where status <> 'CANCELLED'
   and order_date >= add_months(trunc(sysdate, 'MM'), -11)
 group by to_char(order_date, 'YYYY-MM')
 order by 1
```

Label = `MONTH`, Value = `AMOUNT`.

**Region 3: "Requests by status"**, type **Chart** (Donut):

```sql
select initcap(status) status, count(*) cnt
  from p2s_pr_headers
 group by status
 order by 2 desc
```

**Region 4: "Items below reorder level"**, type **Classic Report**:

```sql
select warehouse_name, item_code, item_name, qty_on_hand, reorder_level, uom
  from p2s_v_stock
 where below_reorder = 'Y'
 order by qty_on_hand - reorder_level
```

### Page 10: Purchase Requests (list)

Create Page > **Interactive Report**, source SQL:

```sql
select pr_id,
       pr_number,
       request_date,
       needed_by_date,
       requester_name,
       warehouse_name,
       line_count,
       total_amount,
       status,
       status_css,
       pending_role,
       po_number
  from p2s_v_pr
 where requester_username = :APP_USER
    or p2s_app.user_role in ('MANAGER', 'FINANCE', 'ADMIN')
```

- `PR_NUMBER`: Link to page 11, set `P11_PR_ID` = `#PR_ID#`
- `STATUS`: HTML Expression `<span class="u-pill #STATUS_CSS#">#STATUS#</span>` (hide `STATUS_CSS`, `PR_ID`)
- `TOTAL_AMOUNT`: Format Mask `FML999G999G990D00`
- Button **CREATE** "New Request" (Hot) > Redirect to page 11, clear cache 11. Authorization: `IS_REQUESTER`

### Page 11: Purchase Request (header + lines)

Create Page > **Blank Page**, name "Purchase Request".

**Region "Request"** (Static Content) with these items:

| Item | Type | Notes |
|---|---|---|
| `P11_PR_ID` | Hidden | Value Protected: Yes |
| `P11_PR_NUMBER` | Display Only | |
| `P11_STATUS` | Display Only | |
| `P11_REQUESTER_NAME` | Display Only | |
| `P11_WAREHOUSE_ID` | Select List | LOV `LOV_WAREHOUSES`, required |
| `P11_NEEDED_BY_DATE` | Date Picker | Format Mask `YYYY-MM-DD` |
| `P11_JUSTIFICATION` | Textarea | |
| `P11_TOTAL_AMOUNT` | Display Only | Format `FML999G999G990D00` |
| `P11_CAN_EDIT` | Hidden | |

**Pre-Rendering process "Load request"** (Execute Code), Server-side Condition: Item is NOT NULL `P11_PR_ID`:

```sql
begin
    select pr_number, status, requester_name, warehouse_id, needed_by_date,
           justification, total_amount,
           case when status = 'DRAFT' and requester_username = :APP_USER then 'Y' else 'N' end
      into :P11_PR_NUMBER, :P11_STATUS, :P11_REQUESTER_NAME, :P11_WAREHOUSE_ID, :P11_NEEDED_BY_DATE,
           :P11_JUSTIFICATION, :P11_TOTAL_AMOUNT, :P11_CAN_EDIT
      from p2s_v_pr
     where pr_id = :P11_PR_ID;
end;
```

**Region "Lines"** (Classic Report), Server-side Condition: Item is NOT NULL `P11_PR_ID`:

```sql
select pr_line_id, line_no, item_code, item_name, uom, quantity, est_unit_price, line_amount,
       'Delete' delete_link
  from p2s_v_pr_lines
 where pr_id = :P11_PR_ID
 order by line_no
```

- `DELETE_LINK`: Link > target URL `javascript:apex.page.submit({request:'DELETE_LINE', set:{'P11_LINE_ID':#PR_LINE_ID#}});`
  Server-side condition on the column: Item = Value, `P11_CAN_EDIT` = `Y`
- Add hidden item `P11_LINE_ID`

**Region "Approval history"** (Classic Report), condition: `P11_PR_ID` is not null:

```sql
select approval_level, approver_role, status, action_by_name, action_on, comments
  from p2s_v_pr_history
 where pr_id = :P11_PR_ID
 order by approval_level
```

**Buttons and processes**

| Button | Shown when (Server-side Condition) | Process code |
|---|---|---|
| `CREATE` "Create Request" | `P11_PR_ID` is null | see below |
| `ADD_LINE` "Add Line" | `P11_CAN_EDIT` = `Y` | Redirect to page 12 with `P12_PR_ID` = `&P11_PR_ID.` |
| `SUBMIT_PR` "Submit for Approval" | `P11_CAN_EDIT` = `Y` | `p2s_purchase.submit_pr(:P11_PR_ID);` |
| `CANCEL_PR` "Cancel Request" | `P11_STATUS` in DRAFT, SUBMITTED | `p2s_purchase.cancel_pr(:P11_PR_ID);` |

Process **Create Request** (When Button Pressed: CREATE):

```sql
begin
    :P11_PR_ID := p2s_purchase.create_pr(
        p_warehouse_id   => :P11_WAREHOUSE_ID,
        p_needed_by_date => to_date(:P11_NEEDED_BY_DATE, 'YYYY-MM-DD'),
        p_justification  => :P11_JUSTIFICATION);
end;
```

**Date pickers:** set the Format Mask of every date picker in this app to `YYYY-MM-DD`,
so the `to_date(..., 'YYYY-MM-DD')` calls always match.

Process **Delete line** (Server-side Condition: Request = Value, `DELETE_LINE`):

```sql
p2s_purchase.delete_pr_line(:P11_LINE_ID);
```

Branch after processing: back to page 11 with `P11_PR_ID` = `&P11_PR_ID.` (so the new request stays open).

Make `P11_WAREHOUSE_ID`, `P11_NEEDED_BY_DATE`, `P11_JUSTIFICATION` read-only when `P11_PR_ID` is not null
(Read Only: Item is NOT NULL `P11_PR_ID`).

### Page 12: Add Line (Modal Dialog)

Items: `P12_PR_ID` (Hidden), `P12_ITEM_ID` (Popup LOV, `LOV_ITEMS`, required),
`P12_QUANTITY` (Number, required, min 0.001), `P12_UNIT_PRICE` (Number, optional, help text
"Leave empty to use the item's standard price").

Button `SAVE` > process:

```sql
p2s_purchase.add_pr_line(
    p_pr_id          => :P12_PR_ID,
    p_item_id        => :P12_ITEM_ID,
    p_quantity       => :P12_QUANTITY,
    p_est_unit_price => :P12_UNIT_PRICE);
```

Then a **Close Dialog** process. On page 11, add a Dynamic Action **Dialog Closed** on the Lines region that
submits the page (or refreshes the Lines region and `P11_TOTAL_AMOUNT`).

### Page 20: My Approvals

Interactive Report, Authorization `IS_APPROVER`:

```sql
select pr_id, pr_number, approval_level, approver_role, requester_name, warehouse_name,
       request_date, total_amount, justification, submitted_on
  from p2s_v_pending_approvals
 where p2s_app.user_role = 'ADMIN'
    or approver_role = p2s_app.user_role
 order by submitted_on
```

`PR_NUMBER` links to page 21 with `P21_PR_ID` = `#PR_ID#`.

Add a list entry **badge** for the menu ("My Approvals" with a count), optional:

```sql
select count(*) from p2s_v_pending_approvals
 where p2s_app.user_role = 'ADMIN' or approver_role = p2s_app.user_role
```

### Page 21: Approve / Reject (Modal Dialog)

Items: `P21_PR_ID` (Hidden), display-only items loaded like page 11 (`P21_PR_NUMBER`, `P21_REQUESTER_NAME`,
`P21_TOTAL_AMOUNT`, `P21_JUSTIFICATION`), `P21_COMMENTS` (Textarea).

Pre-Rendering:

```sql
begin
    select pr_number, requester_name, total_amount, justification
      into :P21_PR_NUMBER, :P21_REQUESTER_NAME, :P21_TOTAL_AMOUNT, :P21_JUSTIFICATION
      from p2s_v_pr
     where pr_id = :P21_PR_ID;
end;
```

Lines region: same query as page 11 lines, with `:P21_PR_ID` (without the delete link).

| Button | Process |
|---|---|
| `APPROVE` (Hot, green) | `p2s_purchase.approve_pr(:P21_PR_ID, :P21_COMMENTS);` |
| `REJECT` (red) | `p2s_purchase.reject_pr(:P21_PR_ID, :P21_COMMENTS);` |

Then Close Dialog. The package already blocks self-approval, wrong level, and rejection without a reason;
do not repeat these rules in APEX validations.

### Page 30: Purchase Orders

Interactive Report:

```sql
select po_id, po_number, order_date, expected_date, pr_number, supplier_name, warehouse_name,
       total_amount, qty_ordered, qty_received, status, status_css
  from p2s_v_po
```

`PO_NUMBER` links to page 32. `STATUS` as a pill (same HTML Expression as page 10).
Button `CREATE_PO` "Create PO from Request" > page 31. Authorization: `IS_FINANCE`.

### Page 31: Create Purchase Order (Modal Dialog, Authorization `IS_FINANCE`)

Items:

- `P31_PR_ID`: Select List, required, LOV SQL:

```sql
select pr_number || ' - ' || requester_name || ' - ' || to_char(total_amount, 'FM999G999G990D00') d,
       pr_id r
  from p2s_v_pr
 where status = 'APPROVED'
 order by pr_number
```

- `P31_SUPPLIER_ID`: Select List, `LOV_SUPPLIERS`, required
- `P31_EXPECTED_DATE`: Date Picker, Format Mask `YYYY-MM-DD`

Button `CREATE` > process:

```sql
declare
    l_po_id number;
begin
    l_po_id := p2s_purchase.create_po_from_pr(
        p_pr_id         => :P31_PR_ID,
        p_supplier_id   => :P31_SUPPLIER_ID,
        p_expected_date => to_date(:P31_EXPECTED_DATE, 'YYYY-MM-DD'));
end;
```

Close Dialog.

### Page 32: Purchase Order (details)

Item `P32_PO_ID` (Hidden). Region "Order" (Classic Report or display items):

```sql
select po_number, order_date, expected_date, supplier_name, pr_number, warehouse_name, status, total_amount
  from p2s_v_po
 where po_id = :P32_PO_ID
```

Region "Lines":

```sql
select line_no, item_code, item_name, uom, qty_ordered, qty_received, qty_remaining, unit_price, line_amount
  from p2s_v_po_lines
 where po_id = :P32_PO_ID
 order by line_no
```

Region "Receipts":

```sql
select grn_id, grn_number, receipt_date, status, received_by_name
  from p2s_v_grn
 where po_id = :P32_PO_ID
 order by grn_id
```

Button `RECEIVE` "Receive Goods" (Authorization `IS_STOREKEEPER`), shown when the PO status is OPEN or PARTIAL:

```sql
-- Server-side Condition: Rows returned
select 1 from p2s_po_headers where po_id = :P32_PO_ID and status in ('OPEN', 'PARTIAL')
```

Process:

```sql
:P32_GRN_ID := p2s_purchase.create_grn(p_po_id => :P32_PO_ID);
```

(add hidden item `P32_GRN_ID`), then branch to page 41 with `P41_GRN_ID` = `&P32_GRN_ID.`.

### Page 40: Goods Receipts

Interactive Report:

```sql
select grn_id, grn_number, receipt_date, po_number, supplier_name, warehouse_name,
       received_by_name, line_count, status, posted_on
  from p2s_v_grn
```

`GRN_NUMBER` links to page 41.

### Page 41: Goods Receipt (Authorization `IS_STOREKEEPER`)

Items: `P41_GRN_ID` (Hidden), `P41_PO_LINE_ID` (Select List), `P41_QTY` (Number), `P41_STATUS` (Display Only).

Pre-Rendering:

```sql
begin
    select status into :P41_STATUS from p2s_grn_headers where grn_id = :P41_GRN_ID;
end;
```

Region "Header":

```sql
select grn_number, po_number, supplier_name, warehouse_name, receipt_date, status, received_by_name
  from p2s_v_grn
 where grn_id = :P41_GRN_ID
```

Region "Lines on this receipt":

```sql
select line_no, item_code, item_name, uom, qty_ordered, po_qty_received, po_qty_remaining, qty_received
  from p2s_v_grn_lines
 where grn_id = :P41_GRN_ID
 order by line_no
```

`P41_PO_LINE_ID` LOV (only lines that still have a remaining quantity and are not on this receipt yet):

```sql
select pl.line_no || ' - ' || pl.item_name || ' (remaining ' || pl.qty_remaining || ' ' || pl.uom || ')' d,
       pl.po_line_id r
  from p2s_v_po_lines pl
 where pl.po_id = (select po_id from p2s_grn_headers where grn_id = :P41_GRN_ID)
   and pl.qty_remaining > 0
   and not exists (select 1 from p2s_grn_lines gl
                    where gl.grn_id = :P41_GRN_ID and gl.po_line_id = pl.po_line_id)
 order by pl.line_no
```

| Button | Shown when | Process |
|---|---|---|
| `ADD_LINE` "Add to Receipt" | `P41_STATUS` = `DRAFT` | `p2s_purchase.add_grn_line(:P41_GRN_ID, :P41_PO_LINE_ID, :P41_QTY);` |
| `POST` "Post Receipt" (Hot) | `P41_STATUS` = `DRAFT` | `p2s_purchase.post_grn(:P41_GRN_ID);` |

Posting updates the PO line quantities, the PO status (PARTIAL / RECEIVED) and the stock, in one transaction.
Give `POST` a confirmation message: "Post this receipt? Stock will be updated."

### Page 50: Stock on Hand

Interactive Report:

```sql
select warehouse_name, item_code, item_name, uom, qty_on_hand, reorder_level, standard_price,
       stock_value, below_reorder, last_movement_on
  from p2s_v_stock
```

Highlight rows where `BELOW_REORDER = 'Y'` (Actions > Format > Highlight) and save it as the default report.
Button `ADJUST` "Adjust Stock" > page 52 (Authorization `IS_STOREKEEPER`).

### Page 51: Stock Movements

Interactive Report:

```sql
select movement_date, movement_type, warehouse_name, item_code, item_name, uom,
       quantity, balance_after, ref_type, ref_number, reason, created_by
  from p2s_v_movements
 order by movement_date desc
```

### Page 52: Stock Adjustment (Modal Dialog, Authorization `IS_STOREKEEPER`)

Items: `P52_WAREHOUSE_ID` (`LOV_WAREHOUSES`), `P52_ITEM_ID` (`LOV_ITEMS`), `P52_QUANTITY`
(Number, help "Positive to add, negative to remove"), `P52_REASON` (Textarea, required).

```sql
p2s_stock.adjust_stock(
    p_warehouse_id => :P52_WAREHOUSE_ID,
    p_item_id      => :P52_ITEM_ID,
    p_quantity     => :P52_QUANTITY,
    p_reason       => :P52_REASON);
```

### Pages 60-64: Administration (Authorization `IS_ADMIN`)

Create Page > **Interactive Report** with **Include Form Page**, one for each table:
`P2S_ITEMS`, `P2S_SUPPLIERS`, `P2S_WAREHOUSES`, `P2S_USERS`, `P2S_APPROVAL_RULES`.
These are master data, so the standard APEX form (Automatic Row Processing) is fine here.
On the users form, hide `PASSWORD_HASH`.

Error log (read only):

```sql
select log_time, app_user, module_name, error_code, error_message, context_info
  from p2s_error_log
 order by log_time desc
```

---

## 6. Navigation menu

Shared Components > Navigation Menu:

| Entry | Page | Authorization |
|---|---|---|
| Dashboard | 1 | |
| Purchase Requests | 10 | |
| My Approvals | 20 | `IS_APPROVER` |
| Purchase Orders | 30 | |
| Goods Receipts | 40 | |
| Stock on Hand | 50 | |
| Stock Movements | 51 | |
| Administration | 60 | `IS_ADMIN` |

---

## 7. Demo script (for the video / reviewers)

1. Log in as **SARA.REQ**: New Request > Main Warehouse > add 2 Laptops and 2 Docking Stations > Submit.
   Total above 1,000, so two approval levels are created.
2. Log in as **OMAR.MGR**: My Approvals > approve (level 1).
   Try to reject without a reason: blocked with a clear message.
3. Log in as **LINA.FIN**: My Approvals > approve (level 2). Purchase Orders > Create PO from Request.
4. Log in as **KHALED.STORE**: open the PO > Receive Goods > receive 1 laptop > Post. PO becomes PARTIAL.
   Try to receive more than ordered: blocked. Receive the rest: PO becomes RECEIVED.
5. Stock on Hand and Stock Movements show the new balance and the movement records.
6. Dashboard: numbers and charts updated.

## 8. Export to GitHub

App Builder > the application > Export / Import > Export. Save the file as `apex/f<app_id>.sql`
in this repository, so the application can be installed from the repo.
