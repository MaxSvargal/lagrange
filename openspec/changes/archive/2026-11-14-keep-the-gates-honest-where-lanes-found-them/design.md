## Context

Each defect has one cause and a fix at its source.

## Decisions

- **D1, the shebang test is one regular expression in `Gatehouse.Shellcheck.shebang?/1`.** The planner and the whole run share it. Only extension-less files are read for a shebang, so a `.py` or `.ex` file is never opened by the whole run. `zsh` is left out: shellcheck cannot check it.
- **D2, the install output goes to a temporary file.** The script shows it only on failure, so the gate's reading of the output is unchanged and a fresh worktree behaves like a warm one.
- **D3, the tag is moved, not the runner.** ExUnit offers no seam for the temporary root, and `Gatehouse.Tests.TmpDir.run/0` was built for this (it is the answer `name-the-load-flakes-and-fix-them-at-their-causes` recorded). The ops test is the only guard, like the one for tracked `tmp/` output.
- **D4, `HostProbeLoopTest` unsets `CLAUDE_CONFIG_DIR` in the environment of the stubbed ssh command.** Tests that need a directory name it in the command they run.
