-- 063: optional sign-in usernames.
--
-- Lauren asked (2026-12-22) for Kyle and Kim to sign in as `kyleduke` and
-- `kimchinquee` — plain usernames, not email addresses. Supabase Auth only
-- signs in by email, so the username is a hub-side alias: the login screen
-- sees an identifier with no "@", finds the user whose username matches,
-- and signs in with that user's email. Email sign-in keeps working exactly
-- as before, and password resets still go to the real mailbox.
--
-- Strictly additive:
--   * one nullable column, IF NOT EXISTS;
--   * a unique index on lower(username), only over rows that have one, so
--     two people can never share a username in any letter case;
--   * list_users() gains one trailing output column. Its return type changes,
--     so it is dropped and recreated inside one transaction with its grants
--     restored (same pattern as 061); older clients ignore the extra field.
--     list_users already returns every member's email to the login screen,
--     so exposing the username alongside it reveals nothing new;
--   * the two usernames are set only where username is still null, so
--     re-running is a no-op and can't clobber a later change.

begin;

alter table public.users add column if not exists username text;

create unique index if not exists users_username_lower_key
  on public.users (lower(username))
  where username is not null;

drop function if exists public.list_users();
create function public.list_users()
returns table (
  id text, name text, email text, role text, initials text, nmls text, phone text,
  birthday date, spouse_name text, spouse_birthday date,
  marriage_anniversary date, work_anniversary date,
  title text, deactivated_at timestamptz, username text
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
         title, deactivated_at, username
  from public.users
  order by created_at asc nulls last, id asc;
$function$;
revoke all on function public.list_users() from public;
grant execute on function public.list_users() to anon, authenticated, service_role;

update public.users set username = 'kyleduke', updated_at = now()
 where id = '5f758530-53e0-4dab-b1c1-4f3d5a978494' and username is null;
update public.users set username = 'kimchinquee', updated_at = now()
 where id = '367806ee-c511-4035-b07e-46c90c980f58' and username is null;

commit;

notify pgrst, 'reload schema';
