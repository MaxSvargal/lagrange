## D1: find the processes by working directory

`/proc/*/cwd` under the slot path finds the coder, its shell and its test
BEAMs whatever their parent is, including ones re-parented to init. A
process group would miss the test BEAMs `mix test` starts with `setsid`.

## D2: the slot's own owner check stays first

Only a slot that `Slot.wait` handed to the new owner is cleared, so a
live loop's processes are never stopped.
