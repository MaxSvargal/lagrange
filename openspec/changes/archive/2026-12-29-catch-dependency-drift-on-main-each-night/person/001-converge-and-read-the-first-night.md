Recommended: converge the dev server after this change lands and read the first night's run as the loop owner the next morning
Blast-radius: contained
Command: journalctl --user -u lagrange-deps-drift --since yesterday | tail -n 40; git -C /srv/git/lagrange.git branch --list 'lane/deps-*'

# Converge and read the first night

Task 3.2 of tasks.md. The role test proves the units the converge writes; only the real host shows that the service runs, which candidates it found, how long the bump lanes took and which lanes reached the mirror. Add a `Done: <YYYY-MM-DD> <who>` line here when the reading is in the design.
