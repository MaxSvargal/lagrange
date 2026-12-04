Recommended: yes, write the loop host's row as the seat `loop`
Blast-radius: contained
Command: none, then add a `Done: <YYYY-MM-DD> <who>` line here

# Name the loop host in the workstation's seats file

Only the owner holds the loop host's account and address, so only the owner
writes the row. The file is outside every repository.

1. Open `~/.config/lagrange/heavy-seats.exs` on the workstation (create it
   if absent).
2. Add the seat row `testing/FR-1444` describes for the repository `axonn`,
   naming the seat `loop`, its SSH target and the mirror remote that
   `.gatehouse.exs:6-10` names today.
3. Run `mix gatehouse.heavy seat --json` in the Axonn checkout and check
   that `loop` is listed.
