Recommended: none
Blast-radius: contained
Command: none, then add a `Done: <YYYY-MM-DD> <who>` line here

# Add the price table of design D10 to `.gatehouse.exs`, before `extensions:`, with the provider's list prices checked against today's price list and `prices_as_of` set to the day they were read: `prices_as_of: "2026-10-06", prices: %{"claude-opus-5-5" => %{input: 4.0, cache_write: 5.0, cache_read: 0.2, output: 20.0}, "claude-sonnet-5-5" => %{input: 2.0, cache_write: 2.5, cache_read: 0.2, output: 10.0}}` (SCR-001). Once `declare-gatehouse-settings-in-one-schema` lands, the keys move under `openspec: [prices:, prices_as_of:]` by its `gates/FR-041`. Done when `mix gatehouse.sessions` prices a transcript of either model with a `usd` that is not null.

Task 3.3 of tasks.md.
