Recommended: none
Blast-radius: coupled
Command: none, then add a `Done: <YYYY-MM-DD> <who>` line here

# After the change lands and the loop host is converged, bump the RESHER pin on the dev server and compile while the watch runs. Record in the design's Measurements, as `MEASURED <date>`, the time from the compile's end to the watch's exit 75, the restart's wall, and that each running loop resumed from its branch with no `crashed` event. Verify one change line and one exit in the unit's journal. {no-behavior: a recorded run on the real host; the logic is graded by 2.1 to 3.3}

Task 4.1 of tasks.md.
