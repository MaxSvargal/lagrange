# git's `record` merge driver (`coding-loop/FR-961`), registered by
# `mix gatehouse.merge_driver` and the root `mix setup`. Loads the driver from
# source, so it runs in a checkout with no build, and always exits 0.

Code.require_file("../lib/gatehouse/merge_drivers/record.ex", __DIR__)
System.halt(Gatehouse.MergeDrivers.Record.main(System.argv()))
