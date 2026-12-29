Recommended: converge the dev server after this change lands, let the 03:00 whole proof run, then read the mirror's map ref and the coverage run's journal as the loop owner
Blast-radius: contained
Command: git -C /srv/git/lagrange.git log -1 --format='%H %s' refs/gatehouse/coverage; git -C /srv/git/lagrange.git cat-file -s refs/gatehouse/coverage:map.etf; journalctl --user -u 'lagrange-green*' --since yesterday | grep -i coverage | tail -n 20

# Converge and read the first map

Task 4.2 of tasks.md. The role test proves the scripts on a stub mirror; only the real host shows that a whole proof's coverage run finishes, how long it takes and that the ref reaches the mirror. Add a `Done: <YYYY-MM-DD> <who>` line here when the reading is in the design.
