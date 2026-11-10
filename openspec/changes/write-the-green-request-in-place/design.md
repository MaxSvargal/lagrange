## Context

`lagrange-green.path` watches the request with `PathChanged` (`deployment/FR-262`). inotify reports the close of a writable file; a rename onto the path reports none of that for the path.

## Decisions

### D1. Write in place, one small write

The hook redirects `printf` onto the existing path and then sets group-write, ignoring a `chmod` refused on a file another pusher owns. The reader takes one sha line, so a single short write cannot be read half done. A failed redirect still writes the marker.

## Enforcement

- `deployment/FR-262/S1` and `S2`: `packages/lagrange_host/test/loop_host_green_proof_test.exs`, the real hook over a real bare mirror: the request keeps its inode across two pushes, and an unwritable request is recorded.
