-- P2S Purchase-to-Stock
-- Demo transactions for the dashboard and reports (fictional data)
-- Runs the real business flow through the packages, then spreads the dates over the last months.
-- Run once, after 01-08 (SQL Workshop > SQL Scripts). Run as the workspace user that is ADMIN in P2S_USERS.

declare
    type t_line  is record (item_code varchar2(30), qty number);
    type t_lines is table of t_line index by pls_integer;

    l_main  number;
    l_north number;

    function wh (p_code in varchar2) return number is
        l_id number;
    begin
        select warehouse_id into l_id from p2s_warehouses where warehouse_code = p_code;
        return l_id;
    end;

    function sup (p_code in varchar2) return number is
        l_id number;
    begin
        select supplier_id into l_id from p2s_suppliers where supplier_code = p_code;
        return l_id;
    end;

    function item (p_code in varchar2) return number is
        l_id number;
    begin
        select item_id into l_id from p2s_items where item_code = p_code;
        return l_id;
    end;

    function ln (p_item in varchar2, p_qty in number) return t_line is
        l t_line;
    begin
        l.item_code := p_item;
        l.qty       := p_qty;
        return l;
    end;

    -- Creates one request and moves it to the target stage:
    -- DRAFT, SUBMITTED, REJECTED, APPROVED, PO (open), PARTIAL, RECEIVED
    procedure scenario (
        p_days_ago      in number,
        p_warehouse     in number,
        p_justification in varchar2,
        p_lines         in t_lines,
        p_stage         in varchar2,
        p_supplier      in varchar2 default 'SUP-001')
    is
        l_pr   number;
        l_po   number;
        l_grn  number;
        l_date date := trunc(sysdate) - p_days_ago;
        l_lvls number;
    begin
        p2s_app.set_test_user('SARA.REQ');
        l_pr := p2s_purchase.create_pr(p_warehouse, null, p_justification);
        for i in 1 .. p_lines.count loop
            p2s_purchase.add_pr_line(l_pr, item(p_lines(i).item_code), p_lines(i).qty);
        end loop;

        update p2s_pr_headers
           set request_date   = l_date,
               needed_by_date = l_date + 14
         where pr_id = l_pr;

        if p_stage = 'DRAFT' then
            return;
        end if;

        p2s_purchase.submit_pr(l_pr);
        update p2s_pr_headers set submitted_on = cast(l_date + 0.4 as timestamp) where pr_id = l_pr;
        if p_stage = 'SUBMITTED' then
            return;
        end if;

        p2s_app.set_test_user('OMAR.MGR');
        if p_stage = 'REJECTED' then
            p2s_purchase.reject_pr(l_pr, 'Budget for this category is already used this month.');
            update p2s_pr_approvals set action_on = cast(l_date + 1 as timestamp) where pr_id = l_pr;
            return;
        end if;
        p2s_purchase.approve_pr(l_pr, 'Approved.');

        select count(*) into l_lvls from p2s_pr_approvals where pr_id = l_pr and status = 'PENDING';
        if l_lvls > 0 then
            p2s_app.set_test_user('LINA.FIN');
            p2s_purchase.approve_pr(l_pr, 'Within budget.');
        end if;
        update p2s_pr_approvals set action_on = cast(l_date + 1 as timestamp) where pr_id = l_pr;
        if p_stage = 'APPROVED' then
            return;
        end if;

        p2s_app.set_test_user('LINA.FIN');
        l_po := p2s_purchase.create_po_from_pr(l_pr, sup(p_supplier), null);
        update p2s_po_headers
           set order_date    = l_date + 2,
               expected_date = l_date + 10
         where po_id = l_po;
        if p_stage = 'PO' then
            return;
        end if;

        p2s_app.set_test_user('KHALED.STORE');
        l_grn := p2s_purchase.create_grn(l_po, 'Delivered by supplier truck.');
        for r in (select po_line_id, qty_ordered from p2s_po_lines where po_id = l_po order by line_no) loop
            p2s_purchase.add_grn_line(
                l_grn,
                r.po_line_id,
                case when p_stage = 'PARTIAL' then greatest(1, floor(r.qty_ordered / 2)) else r.qty_ordered end);
        end loop;
        p2s_purchase.post_grn(l_grn);
        update p2s_grn_headers set receipt_date = l_date + 8 where grn_id = l_grn;
        update p2s_stock_movements
           set movement_date = cast(l_date + 8 + 0.5 as timestamp)
         where ref_type = 'GRN' and ref_id = l_grn;
    end scenario;

    function lines (
        p1 in t_line,
        p2 in t_line default null,
        p3 in t_line default null) return t_lines
    is
        l t_lines;
    begin
        l(1) := p1;
        if p2.item_code is not null then l(2) := p2; end if;
        if p3.item_code is not null then l(3) := p3; end if;
        return l;
    end;
begin
    l_main  := wh('WH-MAIN');
    l_north := wh('WH-NORTH');

    -- Fully received (history over the last months)
    scenario(150, l_main,  'Quarterly office supplies',        lines(ln('ITM-1001', 80), ln('ITM-1002', 400), ln('ITM-1003', 15)), 'RECEIVED');
    scenario(130, l_main,  'New hires - IT equipment',         lines(ln('ITM-2001', 3),  ln('ITM-2002', 3),   ln('ITM-2003', 4)),  'RECEIVED', 'SUP-002');
    scenario(110, l_north, 'Cleaning stock for North branch',  lines(ln('ITM-3001', 40), ln('ITM-3002', 50)),                      'RECEIVED', 'SUP-003');
    scenario(85,  l_north, 'Office supplies - North branch',   lines(ln('ITM-1001', 30), ln('ITM-1002', 150)),                     'RECEIVED');
    scenario(60,  l_main,  'Replacement monitors',             lines(ln('ITM-2003', 3)),                                           'RECEIVED', 'SUP-002');
    scenario(40,  l_main,  'Cleaning materials',               lines(ln('ITM-3001', 25), ln('ITM-3002', 35)),                      'RECEIVED', 'SUP-003');

    -- In progress
    scenario(20,  l_main,  'Laptops for the sales team',       lines(ln('ITM-2001', 4),  ln('ITM-2002', 4)),                       'PARTIAL',  'SUP-002');
    scenario(12,  l_north, 'Paper restock',                    lines(ln('ITM-1001', 40)),                                          'PO');
    scenario(9,   l_main,  'Docking stations for meeting rooms', lines(ln('ITM-2002', 6)),                                         'APPROVED');
    scenario(6,   l_main,  'Monitors for finance team',        lines(ln('ITM-2003', 8)),                                           'SUBMITTED');
    scenario(4,   l_north, 'Pens and staplers',                lines(ln('ITM-1002', 200), ln('ITM-1003', 6)),                      'SUBMITTED');
    scenario(15,  l_north, 'Premium monitors',                 lines(ln('ITM-2003', 10)),                                          'REJECTED');
    scenario(1,   l_main,  'Paper towels for kitchen',         lines(ln('ITM-3002', 20)),                                          'DRAFT');

    -- Stock used by the departments (adjustments), so some items fall below their reorder level
    p2s_app.set_test_user('KHALED.STORE');
    p2s_stock.adjust_stock(l_main,  item('ITM-1001'), -60,  'Issued to departments');
    p2s_stock.adjust_stock(l_main,  item('ITM-1002'), -260, 'Issued to departments');
    p2s_stock.adjust_stock(l_main,  item('ITM-3001'), -18,  'Monthly cleaning usage');
    p2s_stock.adjust_stock(l_north, item('ITM-3002'), -35,  'Monthly cleaning usage');
    p2s_stock.adjust_stock(l_main,  item('ITM-2003'), -1,   'Damaged in transit - written off');

    p2s_app.clear_test_user;
    commit;
    dbms_output.put_line('Demo data created.');
exception
    when others then
        p2s_app.clear_test_user;
        rollback;
        raise;
end;
/

select status, count(*) cnt from p2s_pr_headers group by status order by status;
