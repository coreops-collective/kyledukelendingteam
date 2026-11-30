// Who can be picked as a loan's LO when (re)assigning it, shared by the
// Loan Management spreadsheet and the Loan Drawer so the two never drift.
//
// Kim took Missy out and added Ryan (2026-11-30). Loans already assigned to
// Missy keep that value: loOptionsFor() appends the loan's current LO when
// it isn't in the list, so the dropdown shows the real assignee instead of
// silently displaying the first option.
export const LO_ASSIGN_OPTIONS = ['Kyle', 'Ryan'];

export const loOptionsFor = (current) =>
  (current && !LO_ASSIGN_OPTIONS.includes(current))
    ? [...LO_ASSIGN_OPTIONS, current]
    : LO_ASSIGN_OPTIONS;
