## Evidence

- RESHER inbox triage `~/lanes/rsinbox-1128.md`, D8 (read-only copy on dev1). The command line is not reproduced.
- `lagrange@fc93b5d25:packages/lagrange_loop/lib/lagrange/loop/build_lock.ex:73` and `:103`.

## Decisions

- `ps -o comm=` cannot print arguments, so the fix is in what is asked for, not in a filter over the output; a filter can miss a form.
- The old test asserted the command line; its fixture holder is kept and the new test plants a holder whose argv carries a marker string and asserts the marker is absent.
