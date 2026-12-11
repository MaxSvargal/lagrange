# git's `po` merge driver of gettext catalogs (`coding-loop/FR-2690`),
# registered by `mix gatehouse.merge_driver` and the root `mix setup`. Loads
# the driver from source, so it runs in a checkout with no build; exits 1
# when an entry is left marked.

Code.require_file("../lib/gatehouse/merge_drivers/po.ex", __DIR__)
System.halt(Gatehouse.MergeDrivers.Po.main(System.argv()))
