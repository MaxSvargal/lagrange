Recommended: none
Blast-radius: contained
Command: none, then add a `Done: <YYYY-MM-DD> <who>` line here

# In the same commit, remove from `text: [allow:]` in `.gatehouse.exs` the two entries design D3 quotes (`openspec/specs/{agents,assets}/spec.md` and the archived agents record); `mix gatehouse.step text` passes. Oracle: removing them before 2.1 fails the step on the archived record's Cyrillic.

Task 2.2 of tasks.md.
