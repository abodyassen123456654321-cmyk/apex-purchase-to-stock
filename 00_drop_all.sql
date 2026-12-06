-- P2S Purchase-to-Stock
-- Drop all P2S objects (DEV only)

begin
    for v in (select view_name from user_views
               where view_name like 'P2S\_%' escape '\') loop
        execute immediate 'drop view ' || v.view_name;
    end loop;

    for p in (select object_name from user_objects
               where object_type = 'PACKAGE'
                 and object_name like 'P2S\_%' escape '\') loop
        execute immediate 'drop package ' || p.object_name;
    end loop;

    for t in (select table_name from user_tables
               where table_name like 'P2S\_%' escape '\') loop
        execute immediate 'drop table ' || t.table_name || ' cascade constraints purge';
    end loop;

    for s in (select sequence_name from user_sequences
               where sequence_name like 'P2S\_%' escape '\') loop
        execute immediate 'drop sequence ' || s.sequence_name;
    end loop;
end;
/
