## Context

`mix format FILE` evaluates the root `.formatter.exs`, then every subdirectory's, loads `plugins:` modules and `import_deps:` formatter exports, which needs those deps (and, for path deps, the umbrella package) compiled. On a fresh worktree on 130 that is a compile.

## Decisions

- **D1. Two sources, in order.** First a prebuilt build directory that matches the lock (`~/prepush/lagrange/_build`, read-only, via `MIX_BUILD_PATH`); then the check host's lane-gate entry, which formats the file there and returns the text. Neither starts a compile on the agent host.
- **D2. Refuse, do not fall back to compile.** The fallback that compiles is the fault; its absence is named in the refusal.

## Evidence

- `~/lanes/wavefin-1127.md`, "Rule slips": "A `mix format` in dev compiled lagrange_loop on 130 (162 files, about a minute at load 8). The formatter loads the path deps as plugins." and "Later `MIX_ENV=test mix format` runs reused the test build. Two of them recompiled lagrange_loop files: 3 files in fmt3, and admin_kit's router each time."
- `./.formatter.exs:9`: `subdirectories: ["packages/*", "apps/*", ...]`; `packages/lagrange_admin_kit/.formatter.exs:2-3`: `import_deps` and `plugins: [Phoenix.LiveView.HTMLFormatter]`.
- `packages/gatehouse_openspec/priv/claude_plugin/scripts/format-on-edit.sh:30`: `mix format "$file"` run in the root after `kit_export`, with no build path set.

## Risks / Trade-offs

- [A prebuilt build that is behind the lock formats differently] -> the lock match is checked first; a mismatch routes to the check host.
- [A round trip to the check host per edit] -> one small file over ssh, under a second against a minute of compile.
