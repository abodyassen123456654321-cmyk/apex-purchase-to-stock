-- P2S Purchase-to-Stock
-- P2S_AUTH: application login against P2S_USERS (APEX custom authentication scheme)
--
-- APEX: Shared Components > Authentication Schemes > Create > Custom
--       Authentication Function Name: p2s_auth.authenticate

declare
    l_exists number;
begin
    select count(*) into l_exists
      from user_tab_columns
     where table_name = 'P2S_USERS' and column_name = 'PASSWORD_HASH';
    if l_exists = 0 then
        execute immediate 'alter table p2s_users add (password_hash varchar2(64))';
    end if;
end;
/

create or replace package p2s_auth as

    -- Used by the APEX custom authentication scheme
    function authenticate (
        p_username in varchar2,
        p_password in varchar2) return boolean;

    procedure set_password (
        p_username in varchar2,
        p_password in varchar2);

end p2s_auth;
/

create or replace package body p2s_auth as

    c_min_length constant pls_integer := 8;

    function hash_password (
        p_username in varchar2,
        p_password in varchar2) return varchar2
    is
        l_hash varchar2(64);
    begin
        -- The username is the salt, so equal passwords give different hashes
        select lower(rawtohex(standard_hash(upper(p_username) || ':' || p_password, 'SHA256')))
          into l_hash
          from dual;
        return l_hash;
    end hash_password;

    function authenticate (
        p_username in varchar2,
        p_password in varchar2) return boolean
    is
        l_stored p2s_users.password_hash%type;
    begin
        if p_username is null or p_password is null then
            return false;
        end if;

        select password_hash
          into l_stored
          from p2s_users
         where username  = upper(trim(p_username))
           and is_active = 'Y';

        return l_stored is not null
           and l_stored = hash_password(upper(trim(p_username)), p_password);
    exception
        when no_data_found then
            return false;
    end authenticate;

    procedure set_password (
        p_username in varchar2,
        p_password in varchar2)
    is
        l_hash p2s_users.password_hash%type;
    begin
        if length(p_password) < c_min_length or p_password is null then
            p2s_err.raise_error('The password must have at least ' || c_min_length || ' characters.');
        end if;

        l_hash := hash_password(upper(trim(p_username)), p_password);

        update p2s_users
           set password_hash = l_hash
         where username = upper(trim(p_username));

        if sql%rowcount = 0 then
            p2s_err.raise_error('User ' || p_username || ' not found.');
        end if;
    end set_password;

end p2s_auth;
/

-- Demo password for the four demo users (fictional accounts, shown on the login page)
begin
    p2s_auth.set_password('SARA.REQ',     'Demo#2026');
    p2s_auth.set_password('OMAR.MGR',     'Demo#2026');
    p2s_auth.set_password('LINA.FIN',     'Demo#2026');
    p2s_auth.set_password('KHALED.STORE', 'Demo#2026');
    commit;
end;
/

select object_name, object_type, status
  from user_objects
 where object_name = 'P2S_AUTH'
 order by object_type;
