-- 061: let a team member be deactivated instead of deleted, give members an
-- optional display title, and apply Kim's 2026-11-30 roster changes.
--
-- Kim asked to take Abel off the Team Members page and add Ryan Green as a
-- Jr. LO. The Team page lists public.users, which is also the login table,
-- and it had no notion of "inactive" — the only way off the page was
-- delete_user, which destroys the row and its history. Lauren chose
-- "hide + lock login" (2026-11-30): Abel's row stays, he is hidden from the
-- Team page, and new sign-ins are refused. Reversible by nulling
-- deactivated_at.
--
-- "Jr. LO" is a title, not an access level. Ryan gets loan_officer access;
-- the new nullable `title` column carries the label the Team card shows.
--
-- Strictly additive:
--   * two nullable columns, IF NOT EXISTS;
--   * login() keeps its exact signature and return shape and only gains
--     `deactivated_at is null` — every currently active user (deactivated_at
--     is null for all of them) logs in exactly as before. NOTE: the app no
--     longer calls login() (sign-in is Supabase Auth), so this guard alone
--     does not lock anyone out; 062 does that for Abel;
--   * list_users() gains two trailing output columns. Its return type
--     changes, so it is dropped and recreated inside one transaction and its
--     grants restored; older clients ignore the extra fields;
--   * the two data changes are guarded so re-running is a no-op.
-- Nothing renamed, nothing dropped from the table, no existing value changed
-- except Abel's deactivated_at going from null to a timestamp.

begin;

alter table public.users add column if not exists deactivated_at timestamptz;
alter table public.users add column if not exists title text;

create or replace function public.login(p_email text, p_password text)
returns table (id text, name text, email text, role text, initials text, nmls text, phone text)
language sql
security definer
set search_path to 'public', 'extensions'
as $function$
  select u.id, u.name, u.email, u.role, u.initials, coalesce(u.nmls, ''), coalesce(u.phone, '')
  from public.users u
  where lower(u.email) = lower(p_email)
    and u.password_hash is not null
    and u.password_hash = crypt(p_password, u.password_hash)
    and u.deactivated_at is null
  limit 1;
$function$;

drop function if exists public.list_users();
create function public.list_users()
returns table (
  id text, name text, email text, role text, initials text, nmls text, phone text,
  birthday date, spouse_name text, spouse_birthday date,
  marriage_anniversary date, work_anniversary date,
  title text, deactivated_at timestamptz
)
language sql
security definer
set search_path to 'public'
as $function$
  select id, name, email, role,
         coalesce(initials, '??'),
         coalesce(nmls, ''),
         coalesce(phone, ''),
         birthday, spouse_name, spouse_birthday,
         marriage_anniversary, work_anniversary,
         title, deactivated_at
  from public.users
  order by created_at asc nulls last, id asc;
$function$;
revoke all on function public.list_users() from public;
grant execute on function public.list_users() to anon, authenticated, service_role;

-- Abel Garcia: hide + lock. Keyed on id; no-op if already deactivated.
update public.users
   set deactivated_at = now(), updated_at = now()
 where id = '67b38e54-de61-4703-8ca1-a447eaed81f5'
   and deactivated_at is null;

-- Ryan Green, Jr. LO. The password is a random value nobody knows; an admin
-- sets his real one from Setup. No-op if his email is already on the table.
insert into public.users (name, email, password_hash, role, initials, title)
select 'Ryan Green', 'rgreen@nexalending.com',
       extensions.crypt(gen_random_uuid()::text, extensions.gen_salt('bf', 10)),
       'loan_officer', 'RG', 'Jr. LO'
 where not exists (
   select 1 from public.users where lower(email) = 'rgreen@nexalending.com'
 );

commit;

notify pgrst, 'reload schema';
