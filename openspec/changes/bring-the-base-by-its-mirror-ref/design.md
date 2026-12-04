## Context

`Runner.bring_base/4` (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:1099`) takes `st.brings`, the base name from `Git.start_point/3`, and runs `Git.commit(wt, st.brings)`. With no local branch of that name the result is nil and the first `cond` arm treats nil as "nothing to merge". `left_conflict/2` has the same arm.

## Decisions

- **D1. One resolver.** Add `Git.base_ref(dir, name)` returning `{:ok, ref}` or `{:error, tried}`, trying `origin/NAME`, `server/NAME`, then `NAME`. `bring_base`, `left_conflict` and `fetch_base` call it; no other code reads `st.brings` as a commit.
- **D2. Fetch the remote of the ref.** `Git.pending/2` already fetches a remote when the base reads `remote/branch`, so passing the resolved ref fetches it.
- **D3. Unresolved is an error.** `bring_base` returns `{:error, ask}`; the callers at `packages/lagrange_loop/lib/lagrange/loop/runner.ex:1006` and `packages/lagrange_loop/lib/lagrange/loop/runner.ex:3133` already park on an error.
- **D4. Order.** The mirror comes first so that a stale local branch cannot hide what the mirror holds.

## Risks

A host that names its mirror remote something else is not covered; it parks with `base_unresolved`, which is the visible failure this change wants.
