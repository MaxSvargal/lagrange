# git's `regenerate` merge driver (`landing/FR-017`), registered by
# `mix gatehouse.merge_driver` and the root `mix setup`. Loads the driver from
# source, so it runs in a checkout with no build.

Code.require_file("../lib/gatehouse/merge_drivers/generated.ex", __DIR__)
System.halt(Gatehouse.MergeDrivers.Generated.main(System.argv()))
