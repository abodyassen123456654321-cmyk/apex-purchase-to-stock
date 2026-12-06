-- P2S Purchase-to-Stock
-- Reporting views used by the APEX pages and the dashboard

create or replace view p2s_v_pr as
select h.pr_id,
       h.pr_number,
       h.request_date,
       h.needed_by_date,
       h.status,
       h.total_amount,
       h.justification,
       h.submitted_on,
       h.requester_id,
       u.username       requester_username,
       u.full_name      requester_name,
       h.warehouse_id,
       w.warehouse_name,
       (select count(*) from p2s_pr_lines l where l.pr_id = h.pr_id) line_count,
       (select a.approver_role
          from p2s_pr_approvals a
         where a.pr_id = h.pr_id
           and h.status = 'SUBMITTED'
           and a.status = 'PENDING'
           and a.approval_level = (select min(a2.approval_level)
                                     from p2s_pr_approvals a2
                                    where a2.pr_id  = h.pr_id
                                      and a2.status = 'PENDING')) pending_role,
       (select p.po_number from p2s_po_headers p where p.pr_id = h.pr_id) po_number,
       case h.status
           when 'DRAFT'     then 'u-color-12'
           when 'SUBMITTED' then 'u-warning'
           when 'APPROVED'  then 'u-success'
           when 'CONVERTED' then 'u-info'
           when 'REJECTED'  then 'u-danger'
           else 'u-color-16'
       end status_css
  from p2s_pr_headers h
  join p2s_users      u on u.user_id      = h.requester_id
  join p2s_warehouses w on w.warehouse_id = h.warehouse_id;

create or replace view p2s_v_pr_lines as
select l.pr_line_id,
       l.pr_id,
       l.line_no,
       l.item_id,
       i.item_code,
       i.item_name,
       i.uom,
       l.quantity,
       l.est_unit_price,
       l.line_amount,
       l.notes
  from p2s_pr_lines l
  join p2s_items    i on i.item_id = l.item_id;

-- Approval steps that are waiting right now (the lowest pending level of each submitted request)
create or replace view p2s_v_pending_approvals as
select a.approval_id,
       a.pr_id,
       a.approval_level,
       a.approver_role,
       h.pr_number,
       h.request_date,
       h.total_amount,
       h.justification,
       h.requester_id,
       u.full_name requester_name,
       w.warehouse_name,
       h.submitted_on
  from p2s_pr_approvals a
  join p2s_pr_headers   h on h.pr_id        = a.pr_id
  join p2s_users        u on u.user_id      = h.requester_id
  join p2s_warehouses   w on w.warehouse_id = h.warehouse_id
 where h.status = 'SUBMITTED'
   and a.status = 'PENDING'
   and a.approval_level = (select min(a2.approval_level)
                             from p2s_pr_approvals a2
                            where a2.pr_id  = a.pr_id
                              and a2.status = 'PENDING');

create or replace view p2s_v_pr_history as
select a.approval_id,
       a.pr_id,
       a.approval_level,
       a.approver_role,
       a.status,
       u.full_name action_by_name,
       a.action_on,
       a.comments
  from p2s_pr_approvals a
  left join p2s_users   u on u.user_id = a.action_by_id;

create or replace view p2s_v_po as
select p.po_id,
       p.po_number,
       p.order_date,
       p.expected_date,
       p.status,
       p.total_amount,
       p.pr_id,
       h.pr_number,
       p.supplier_id,
       s.supplier_name,
       h.warehouse_id,
       w.warehouse_name,
       (select nvl(sum(pl.qty_ordered), 0)  from p2s_po_lines pl where pl.po_id = p.po_id) qty_ordered,
       (select nvl(sum(pl.qty_received), 0) from p2s_po_lines pl where pl.po_id = p.po_id) qty_received,
       case p.status
           when 'OPEN'      then 'u-info'
           when 'PARTIAL'   then 'u-warning'
           when 'RECEIVED'  then 'u-success'
           else 'u-color-16'
       end status_css
  from p2s_po_headers p
  join p2s_pr_headers h on h.pr_id        = p.pr_id
  join p2s_suppliers  s on s.supplier_id  = p.supplier_id
  join p2s_warehouses w on w.warehouse_id = h.warehouse_id;

create or replace view p2s_v_po_lines as
select pl.po_line_id,
       pl.po_id,
       pl.line_no,
       pl.item_id,
       i.item_code,
       i.item_name,
       i.uom,
       pl.qty_ordered,
       pl.qty_received,
       pl.qty_ordered - pl.qty_received qty_remaining,
       pl.unit_price,
       pl.line_amount
  from p2s_po_lines pl
  join p2s_items    i on i.item_id = pl.item_id;

create or replace view p2s_v_grn as
select g.grn_id,
       g.grn_number,
       g.receipt_date,
       g.status,
       g.notes,
       g.posted_on,
       g.po_id,
       p.po_number,
       s.supplier_name,
       g.warehouse_id,
       w.warehouse_name,
       u.full_name received_by_name,
       (select count(*) from p2s_grn_lines gl where gl.grn_id = g.grn_id) line_count
  from p2s_grn_headers g
  join p2s_po_headers  p on p.po_id        = g.po_id
  join p2s_suppliers   s on s.supplier_id  = p.supplier_id
  join p2s_warehouses  w on w.warehouse_id = g.warehouse_id
  join p2s_users       u on u.user_id      = g.received_by_id;

create or replace view p2s_v_grn_lines as
select gl.grn_line_id,
       gl.grn_id,
       gl.po_line_id,
       pl.line_no,
       i.item_code,
       i.item_name,
       i.uom,
       pl.qty_ordered,
       pl.qty_received                   po_qty_received,
       pl.qty_ordered - pl.qty_received  po_qty_remaining,
       gl.qty_received
  from p2s_grn_lines gl
  join p2s_po_lines  pl on pl.po_line_id = gl.po_line_id
  join p2s_items     i  on i.item_id     = pl.item_id;

-- Every active item in every active warehouse, with its balance (zero when never received)
create or replace view p2s_v_stock as
select w.warehouse_id,
       w.warehouse_code,
       w.warehouse_name,
       i.item_id,
       i.item_code,
       i.item_name,
       i.uom,
       i.reorder_level,
       i.standard_price,
       nvl(b.qty_on_hand, 0)                              qty_on_hand,
       round(nvl(b.qty_on_hand, 0) * i.standard_price, 2) stock_value,
       case when nvl(b.qty_on_hand, 0) <= i.reorder_level then 'Y' else 'N' end below_reorder,
       b.updated_on last_movement_on
  from p2s_warehouses w
 cross join p2s_items i
  left join p2s_stock_balances b
         on b.warehouse_id = w.warehouse_id
        and b.item_id      = i.item_id
 where w.is_active = 'Y'
   and i.is_active = 'Y';

create or replace view p2s_v_movements as
select m.movement_id,
       m.movement_date,
       m.movement_type,
       m.warehouse_id,
       w.warehouse_name,
       m.item_id,
       i.item_code,
       i.item_name,
       i.uom,
       m.quantity,
       m.balance_after,
       m.ref_type,
       m.ref_id,
       case m.ref_type
           when 'GRN' then (select g.grn_number from p2s_grn_headers g where g.grn_id = m.ref_id)
       end ref_number,
       m.reason,
       m.created_by
  from p2s_stock_movements m
  join p2s_warehouses      w on w.warehouse_id = m.warehouse_id
  join p2s_items           i on i.item_id      = m.item_id;

-- One row of headline numbers for the dashboard
create or replace view p2s_v_kpi as
select (select count(*) from p2s_pr_headers where status = 'SUBMITTED')                     prs_pending,
       (select count(*) from p2s_pr_headers where status = 'APPROVED')                      prs_ready_for_po,
       (select count(*) from p2s_po_headers where status in ('OPEN','PARTIAL'))             pos_open,
       (select nvl(sum(total_amount), 0) from p2s_po_headers
         where order_date >= trunc(sysdate, 'MM') and status <> 'CANCELLED')                po_amount_this_month,
       (select count(*) from p2s_v_stock where below_reorder = 'Y')                         items_below_reorder,
       (select nvl(sum(stock_value), 0) from p2s_v_stock)                                   stock_value
  from dual;

select view_name from user_views where view_name like 'P2S\_V\_%' escape '\' order by 1;
