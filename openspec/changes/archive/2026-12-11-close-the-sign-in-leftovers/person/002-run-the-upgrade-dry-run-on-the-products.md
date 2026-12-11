Recommended: none
Blast-radius: contained
Command: none, then add a `Done: <YYYY-MM-DD> <who>` line here

# After 2.3.1, with read access to the Axonn, Reelsberry and RESHER repositories, run the dry run of the upgrade step (`Upgrade.notice_calls/3`) on each, read-only, and record here each product call of `:change_password` whose actor is not the record that it names, or that it names none. A person's task: the loop host has no GitHub access to Axonn or Reelsberry. {no-behavior: a recorded read-only run; the step is graded by 2.3.1}

Task 2.3.2 of tasks.md.

## Result

- Axonn at d158da4ad: none. 0 call(s) of `:change_password` in lib/, none on `Lagrange.Accounts.User`.
- Reelsberry at 9cc7d92: none. 0 call(s) of `:change_password` in lib/, none on `Lagrange.Accounts.User`.
- RESHER at 0944d52a: none. 4 call(s) of `:change_password` in lib/, none on `Lagrange.Accounts.User`.

Done: 2026-11-21 MaxSvargal
