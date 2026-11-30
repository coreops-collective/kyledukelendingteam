-- 062: actually lock Abel Garcia's sign-in.
--
-- 061 deactivated Abel (public.users.deactivated_at) and added a
-- `deactivated_at is null` guard to public.login(). That guard is real but
-- inert: the hub stopped calling public.login() when sign-in moved to
-- Supabase Auth (Login.jsx → supabase.auth.signInWithPassword), so Abel's
-- auth.users account could still sign in. Lauren's 2026-11-30 decision was
-- "hide + lock login"; this is the lock.
--
-- Supabase Auth refuses sign-in and token refresh while banned_until is in
-- the future, so 'infinity' blocks new logins and lets any open session die
-- at its next refresh. Nothing is deleted: his auth account, profile row and
-- history stay. To undo: set banned_until = null for this email.
--
-- Guarded on banned_until is null, so re-running is a no-op and can't
-- override a different ban set later from the dashboard.

update auth.users
   set banned_until = 'infinity', updated_at = now()
 where lower(email) = 'abel.garcia@valorhl.com'
   and banned_until is null;

notify pgrst, 'reload schema';
