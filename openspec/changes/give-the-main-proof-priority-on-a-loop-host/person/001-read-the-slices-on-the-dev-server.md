Recommended: run the command as the loop owner after the next converge of the dev server, and paste its output into the design's Measurements
Blast-radius: contained
Command: systemctl --user show prepush.slice app.slice -p CPUWeight -p IOWeight -p MemoryHigh -p MemoryMax; systemctl --user status 'lagrange-prepush-*' | grep CGroup; journalctl --user -u 'lagrange-prepush-*' | grep 'memory peak' | tail -n 5

# Read the slices on the dev server

Task 2.2 of tasks.md. The role tests prove the files the converge writes; only the running host shows that its user manager applied them, that a proof runs in `prepush.slice`, and how much memory a proof peaked at there. Add a `Done: <YYYY-MM-DD> <who>` line here when the reading is in the design.

Done: 2026-11-13 orchestrator
