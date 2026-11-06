## 1. Foreign rows and own rows

- [x] 1.1 Add to `packages/lagrange_app/test/support/probe_fixture.ex` a visitor resource that follows the account and an update operation with and without an ownership check. Write `platform/FR-221/S1` to `S3` first in `packages/lagrange_app/test/lagrange_app/probe_test.exs`; S1 and S2 are red where the unscoped clause copies `user_id`. Then change `foreign_row/2` by design D1. Verify S1 to S3 and the existing probe tests. Oracle: the foreign row's ownership values differ from the probe's own row's, read back from the fixture repo.
  Fault-injection: packages/lagrange_app/lib/lagrange_app/probe.ex -- default_return `owner = [ visitor_id: Base.url_encode64(:crypto.strong_rand_bytes(16), padding: false), user_id: other && other.user.id ] for {name, value} <- owner, value != nil, Ash.Resource.Info.attribute(resource, name), into: copied(resource, row, @owners), do: {name, value}` -> `nil` in LagrangeApp.Probe.others/3, line 1469
  Caught-by: packages/lagrange_app/test/lagrange_app/probe_test.exs:138 -- "every finding says what the probe tried and the rule the result broke"
- [x] 1.2 Write `platform/FR-222/S1` first; red where `own_row/2` with accounts returns nothing for the visitor scope. Then add the visitor clause by D2. Verify S1. Oracle: the report's submitted variants for the update include `filled` on a row whose `visitor_id` is the session's.
  Fault-injection: packages/lagrange_app/lib/lagrange_app/probe.ex -- default_return `with visitor when is_binary(visitor) <- probe |> conn() |> Plug.Conn.get_session(:visitor_id), [] <- Ash.read!(resource, authorize?: false) |> Enum.filter(&(&1.visitor_id == visitor)) do owned = for {name, value} <- owner, Ash.Resource.Info.attribute(resource, name), into: %{visitor_id: visitor}, do: {name, value} Ash.Seed.seed!(resource, Map.merge(defaults(resource), owned)) end` -> `nil` in LagrangeApp.Probe.own_visitor_row/3, line 1590
  Caught-by: packages/lagrange_app/test/lagrange_app/probe_test.exs:91 -- "platform/FR-222/S1 a signed-in probe updates a visitor row of its own"

## 2. Readable relation rows

- [x] 2.1 Add a related resource readable by anyone and one readable by its account only to the fixture. Write `platform/FR-223/S1` and `S2` first; S1 is red where `foreign_ids/3` takes the first row. Then add the readability check by D3. Verify S1 and S2. Oracle: the set of relation values the probe submitted expecting a refusal holds no row `Ash.can?` admits for the probe's owner.
  Fault-injection: packages/lagrange_app/lib/lagrange_app/probe.ex -- default_return `Ash.Policy.Authorizer in Ash.Resource.Info.authorizers(resource) and Ash.can?( {resource, Ash.Resource.Info.primary_action!(resource, :read).name}, owner.user, Keyword.take(opts(resource), [:tenant]) ++ [data: row] )` -> `nil` in LagrangeApp.Probe.readable?/3, line 1343
  Caught-by: packages/lagrange_app/test/lagrange_app/probe_test.exs:113 -- "platform/FR-223 platform/FR-223/S1 an order on another seller's public item is not probed"

## 3. Gates

- [x] 3.1 Run `mix gatehouse.openspec.id_next platform --peek` and confirm `platform/FR-221` to `FR-223` are still this change's, renumbering spec, contract and tasks if another change took one. Then run `mix precommit`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate aim-the-probe-only-at-rows-beyond-its-reach --strict`. Verify each exits 0.
  {no-behavior: gate runs; no logic}
