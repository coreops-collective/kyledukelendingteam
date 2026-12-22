import { USERS } from '../data/users.js';
import { supabase } from './supabase.js';

const KEY = 'kdt_user_id';
const USER_KEY = 'kdt_user';
const LOGIN_AT_KEY = 'kdt.login_at';

// Absolute session cap. Twelve hours from login → forced logout regardless
// of activity. Closes the "logged in forever on a borrowed laptop" hole
// with zero UX friction — nobody's on the app for 12 straight hours in a
// day, and a browser tab kept open overnight quietly kicks to Login when
// the user comes back. No idle timer (deliberately — the team uses
// personal devices and a 30-min kick would just be annoying).
const SESSION_MAX_MS = 12 * 60 * 60 * 1000;

function isExpired() {
  const stamp = Number(sessionStorage.getItem(LOGIN_AT_KEY) || 0);
  if (!stamp) return false; // pre-cap sessions grandfathered — they'll get a cap on next login
  return Date.now() - stamp > SESSION_MAX_MS;
}

// We cache the full user record returned by the login RPC because the
// client doesn't have read access to the locked-down public.users table —
// looking the user up by id in the in-memory USERS array would fail.
// Falls back to USERS-by-id for sessions that pre-date this change.
// Also enforces the absolute session cap: an expired session self-clears
// and returns null on the next read.
export function getCurrentUser() {
  if (isExpired()) {
    clearSession();
    return null;
  }
  const raw = sessionStorage.getItem(USER_KEY);
  if (raw) {
    try { return JSON.parse(raw); } catch { /* fall through */ }
  }
  const id = sessionStorage.getItem(KEY);
  return id ? USERS.find(u => u.id === id) : null;
}

function clearSession() {
  sessionStorage.removeItem(KEY);
  sessionStorage.removeItem(USER_KEY);
  sessionStorage.removeItem(LOGIN_AT_KEY);
}

export function setCurrentUser(u) {
  if (u) {
    sessionStorage.setItem(KEY, u.id);
    sessionStorage.setItem(USER_KEY, JSON.stringify(u));
    sessionStorage.setItem(LOGIN_AT_KEY, String(Date.now()));
  } else {
    clearSession();
  }
  window.dispatchEvent(new Event('kdt-auth-changed'));
}

export function isBranchManager() {
  const u = getCurrentUser();
  return !!(u && u.role === 'branch_manager');
}

export function isAdmin() {
  const u = getCurrentUser();
  // LOA (loan_officer_assistant) intentionally has admin-tier
  // permissions — it's a title-only distinction from Admin. Kim
  // asked to add LOA as a role but keep Abel's existing permissions
  // exactly. Anything gated by isAdmin() stays available to LOA.
  return !!(u && (u.role === 'branch_manager' || u.role === 'admin' || u.role === 'loan_officer_assistant'));
}

// Who may administer OTHER users — create, delete, change a role or set a
// password. Deliberately narrower than isAdmin(): that one includes
// loan_officer_assistant so Abel keeps admin-tier PAGE access, which is what
// Kim asked for. Administering accounts is a different privilege.
//
// This mirrors _require_admin() in migration 058 exactly. If the two ever
// disagree, the UI offers a control the database refuses and the user gets a
// permission error instead of simply not being offered it.
export function canManageUsers() {
  const u = getCurrentUser();
  return !!(u && (u.role === 'branch_manager' || u.role === 'admin'));
}

// Called from App.jsx on mount + on window focus + on a periodic timer.
// If the session just expired, fires kdt-auth-changed so the router
// re-renders and returns the user to Login.
export function enforceSessionCap() {
  if (isExpired()) {
    clearSession();
    window.dispatchEvent(new Event('kdt-auth-changed'));
    return true;
  }
  return false;
}

// Sign the user out of Supabase Auth AND clear our local profile
// cache. Kept as a single call so every "log out" button in the app
// tears down both sides at once.
export async function signOutSupabase() {
  try { await supabase.auth.signOut(); } catch { /* still clear locally */ }
  setCurrentUser(null);
}

// Look up the user's public.users profile row by email — role + name +
// the numeric-ish id the rest of the app uses for `me`. Called after a
// successful Supabase Auth sign-in so the existing isBranchManager /
// isAdmin / audit code keeps working unchanged.
// Turn whatever was typed in the login box into the email Supabase Auth
// needs. Anything containing "@" is already an email and passes straight
// through. Anything else is treated as a username (migration 063) and
// mapped to that member's email: first from the USERS list the app loads
// before the login screen renders, then — if that load failed — from the
// list_users RPC directly. Returns null when no member has that username;
// the caller shows the same generic error as a wrong password, so the
// screen never confirms whether a username exists.
export async function resolveLoginEmail(identifier) {
  const raw = (identifier || '').trim();
  if (!raw) return null;
  if (raw.includes('@')) return raw;
  const want = raw.toLowerCase();
  const match = (list) => (list || []).find((u) => (u.username || '').toLowerCase() === want);
  let hit = match(USERS);
  if (!hit) {
    try {
      const { data } = await supabase.rpc('list_users');
      hit = match(data);
    } catch { /* fall through to null */ }
  }
  return hit?.email || null;
}

export async function loadProfileByEmail(email) {
  const target = (email || '').trim().toLowerCase();
  if (!target) return null;
  try {
    const { data, error } = await supabase
      .from('users')
      .select('id,name,email,role')
      .ilike('email', target)
      .limit(1);
    if (error) return null;
    return (data && data[0]) || null;
  } catch { return null; }
}
