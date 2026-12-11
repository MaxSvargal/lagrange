## MODIFIED Requirements

### Requirement: `coding-loop/FR-446` - a warm seed per lock key

The loop host SHALL keep a seed per key under `_loop/warm/<key>/`, where
`key` is the hash of `mix.lock`, the Elixir version, the OTP release,
`MIX_ENV` and the dependency-naming `config/*.exs` files. A seed SHALL hold
`deps/` and the dependency apps of `_build/<env>/lib`, and a `COMPLETE`
file written last by rename with a manifest of file sizes. A seed without
`COMPLETE`, or whose files do not match the manifest, SHALL NOT be read and
SHALL be rebuilt. After a landing moves the base, the watch SHALL build the
seed of the new key when it is absent, one writer per key and one build per
scratch checkout at a time. A new key's build SHALL start from the `deps/`
and `_build` of the newest whole seed its scratch checkout built: when the
scratch no longer holds them it SHALL copy them from that seed first, and
when the dependency-naming config files equal that seed's it SHALL compile
only the dependencies Mix finds stale (`mix deps.loadpaths`), else every
dependency (`mix deps.compile`). The build SHALL record its `wall_ms` and
`cpu_ms` in its `prepared` event (`coding-loop/FR-1633`). The host SHALL
keep the newest 3 keys and drop a key unused for 7 days, never the key of a
live slot.

#### Scenario: a changed lock builds a new seed once {#coding-loop/FR-446/S1}
- **GIVEN** a base whose `mix.lock` changed and two watch ticks at once
- **WHEN** both find the new key absent
- **THEN** one builds it, the other finds `COMPLETE` and builds nothing, and the key differs from the old one

#### Scenario: a half-written or damaged seed is not read {#coding-loop/FR-446/S2}
- **GIVEN** a seed with no `COMPLETE`, and one whose file is shorter than its manifest says
- **WHEN** a slot is seeded
- **THEN** neither is read, both are rebuilt, and the slot holds the whole copy

#### Scenario: pruning spares a live key {#coding-loop/FR-446/S3}
- **GIVEN** 5 keys, one of them unused for 8 days and held by a live slot
- **WHEN** the host prunes
- **THEN** the 3 newest and the live key remain

#### Scenario: a new key starts from the newest seed {#coding-loop/FR-446/S4}
- **GIVEN** a whole seed of a product with one package, a scratch checkout since removed, and a base commit that changes one dependency's version in `mix.lock`
- **WHEN** the watch builds the new key's seed with a stub `mix`
- **THEN** the package ran `mix deps.loadpaths`, no dependency compiled again, the new seed holds the package's dependency build, the old seed is still whole, and the `prepared` event names the old key as the one it started from
