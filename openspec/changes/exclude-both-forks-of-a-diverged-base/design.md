## D1. The base is a throwaway merge commit

`fork/2` returns a commit, because `Ops.LoopRehearsal` reads
`FORK..HEAD` and the others read `git diff FORK` and `git show FORK:path`.
`git merge-tree --write-tree LOCAL_FORK UPSTREAM_FORK` prints the merged
tree; `git commit-tree TREE -p LOCAL_FORK -p UPSTREAM_FORK` wraps it in an
unreferenced commit. No ref is written; git collects it later. A conflict
(non-zero exit) or an older git without `--write-tree` falls back to the
local fork.
