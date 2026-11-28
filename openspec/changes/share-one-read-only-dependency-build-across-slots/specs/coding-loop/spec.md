## ADDED Requirements

### Requirement: `coding-loop/FR-1602` - one read-only dependency build per key, linked into every slot

Once a warm seed of a key (`coding-loop/FR-446`) is sealed, the loop host SHALL point each link of its dependency
builds that names the seed's source at the seed's own `deps/`, and SHALL remove the write bits of every file and
directory under the key, keeping read and execute for the group. The seed's last use SHALL be recorded beside the key
(`<warm>/<key>.used`), never inside it. Seeding a slot SHALL make each `deps/<dep>`, each `_build/test/lib/<dep>` and
each package's `_build/test/lib/<dep>` held by the seed at the slot's key a symbolic link to the seed's entry, never a
copy or a hard link, and SHALL leave the slot's own apps to compile into the slot's `_build`. A write into a linked
entry SHALL fail and leave the seed's files as its manifest names them.

#### Scenario: a linked slot compiles no dependency and writes nothing in the store {#coding-loop/FR-1602/S1}
- **GIVEN** a sealed seed of key K holding `deps/dep_a` and `_build/test/lib/dep_a`, and a new slot at key K
- **WHEN** the slot is seeded and `mix compile` runs in it
- **THEN** the slot's `deps/dep_a` and `_build/test/lib/dep_a` are links into the seed, the compile builds no dependency, and no file under the seed changed its size or time

#### Scenario: a write into the store fails loudly {#coding-loop/FR-1602/S2}
- **GIVEN** the slot of S1
- **WHEN** a process writes `deps/dep_a/lib/dep_a.ex` through the slot, in place
- **THEN** the write fails with `eacces`, the seed's file is unchanged, and another slot at key K reads the old bytes

#### Scenario: the store's links point into the store {#coding-loop/FR-1602/S3}
- **GIVEN** a source whose `_build/test/lib/dep_a/priv` links to the source's `deps/dep_a/priv`
- **WHEN** the seed is filled and sealed
- **THEN** the seed's link names the seed's `deps/dep_a/priv`, no file under the key has a write bit, and seeding writes only `<key>.used` beside the key

### Requirement: `coding-loop/FR-1603` - a dependency changes only in a private copy asked for by a command

An agent's write to a path under `deps/`, `assets/node_modules/`, or to a `mix.lock` or `package-lock.json`, SHALL be
refused with a message that names the path, the key of the shared build and the command `mix lagrange.slot.own_deps`.
That command SHALL replace each linked dependency entry of the slot it runs in with a writable copy owned by the
caller, and SHALL mark the slot `own <key>` in its key file; seeding SHALL NOT link a slot so marked. At the slot's
return its private entries SHALL be removed and the mark dropped, and no private copy SHALL be written to the store.

#### Scenario: an agent's write to a dependency is refused with the way out {#coding-loop/FR-1603/S1}
- **GIVEN** an agent session in a linked slot
- **WHEN** it runs `sed -i s/a/b/ deps/dep_a/lib/dep_a.ex`
- **THEN** the guard refuses it with a message naming `deps/dep_a/lib/dep_a.ex`, the key and `mix lagrange.slot.own_deps`, and the file is unchanged

#### Scenario: the private copy stays private {#coding-loop/FR-1603/S2}
- **GIVEN** the slot of S1
- **WHEN** `mix lagrange.slot.own_deps` runs there, the agent changes `deps/dep_a/lib/dep_a.ex`, and the slot is prepared again at the same key
- **THEN** the slot's entries are real directories holding the change, the key file reads `own K`, the slot is not linked again, and the seed and other slots hold the old bytes

#### Scenario: the slot links again after its return {#coding-loop/FR-1603/S3}
- **GIVEN** the slot of S2
- **WHEN** its loop ends, the slot is returned and taken by the next loop at key K
- **THEN** its dependency entries are links into the seed again and the change is gone

### Requirement: `coding-loop/FR-1604` - dependency builds are made ahead and collected after

After a base move, after a pin raise and on each watch tick, the watch SHALL build, one at a time and at the lowest
CPU and IO priority, the missing seed of the base, of each pin-raise lane's head and of each live `loop/*` or
`lane/*` branch whose `mix.lock` differs from the base's, newest first. Collection stays that of `coding-loop/FR-446`
(the 3 newest keys, and a key unused for 7 days); a key that a live slot's key file names, and the base's key, SHALL
never be collected.

#### Scenario: a branch on another lock finds its key built {#coding-loop/FR-1604/S1}
- **GIVEN** a live branch `lane/x` whose `mix.lock` differs from the base's, and no seed of its key
- **WHEN** a watch tick runs and then a loop takes a slot for `lane/x`
- **THEN** the tick built the key under the lowest priority, and the slot is seeded from it, not prepared cold

#### Scenario: a pin raise builds its key ahead {#coding-loop/FR-1604/S2}
- **GIVEN** a pin-raise lane whose head moves the lock
- **WHEN** the next watch tick runs
- **THEN** the seed of the lane head's key is built before the lane lands

#### Scenario: a key a slot links is never collected {#coding-loop/FR-1604/S3}
- **GIVEN** three keys beyond the 3 newest, each unused for 30 days: the base's, one named by a slot's key file, and one no slot or branch names
- **WHEN** the watch collects
- **THEN** only the third is removed, its read-only directories included

### Requirement: `coding-loop/FR-1605` - `node_modules` shared the same way

The loop host SHALL keep one read-only `node_modules` per key of a product's `assets/package-lock.json` bytes and the
Node version, filled once by `npm ci` outside any slot, and SHALL make a slot's `assets/node_modules` a link to it
when that key is whole, in place of a clone or an `npm ci` in the slot. A slot whose key is not whole SHALL get
`node_modules` as it does today.

#### Scenario: two slots on one lock share one node_modules {#coding-loop/FR-1605/S1}
- **GIVEN** a product with `assets/package-lock.json` and two slots at the same lock
- **WHEN** both are prepared
- **THEN** `npm ci` ran once, outside the slots, and both `assets/node_modules` are links to the same read-only tree

#### Scenario: another lock gets its own tree {#coding-loop/FR-1605/S2}
- **GIVEN** the store of S1 and a slot whose `package-lock.json` differs
- **WHEN** it is prepared
- **THEN** it does not link the first tree, and gets a tree of its own key once built

### Requirement: `coding-loop/FR-1611` - a slot starts from a prebuilt copy of the product's own app builds

The loop host SHALL keep, for each commit of main that the watch prebuilt, the compiled `_build` of the product's own
apps and of each umbrella package for `MIX_ENV` test and dev, at the lowest CPU and IO priority, after every main
landing and every pin raise, starting from the build of the previous prebuilt commit. A slot SHALL start from a
private copy of the build of its base commit, or of its nearest prebuilt ancestor, relocated to the slot's path so that
no manifest names another working directory, and the copy SHALL be a copy, never a link. The slot's first compile
SHALL rebuild only the files its branch changed, their dependents and the modules that hold their own path. A slot
with no prebuilt ancestor SHALL prepare cold as before. A source file's modification time SHALL NOT be changed to
steer the compile.

#### Scenario: the first compile rebuilds only what the branch changed {#coding-loop/FR-1611/S1}
- **GIVEN** a prebuilt build of commit C of a fixture project with two own apps and one app depending on the other, and a slot at C whose branch changed one file of the first app by an edit that keeps the file's size
- **WHEN** the slot is started and `mix compile` runs in it
- **THEN** Mix compiles that file and the files that depend on it, and no file of any other app

#### Scenario: a copy at another path compiles nothing when nothing changed {#coding-loop/FR-1611/S2}
- **GIVEN** the build of S1 made at path P and a slot at path Q, the checkout's files carrying newer modification times than the build
- **WHEN** the slot is started and `mix compile` runs
- **THEN** Mix compiles no file except modules that hold their own path, no file of the store changed, and no source file's modification time was set by the loop

#### Scenario: a slot with no build of its base takes the nearest ancestor's {#coding-loop/FR-1611/S3}
- **GIVEN** prebuilt builds of commits C1 and C3 on one line, and a slot at C2 between them, and a second slot on an unrelated root commit
- **WHEN** both are started
- **THEN** the first copies the build of C1 and compiles the difference, and the second prepares cold

#### Scenario: a prebuild after a landing is incremental and quiet {#coding-loop/FR-1611/S4}
- **GIVEN** the build of commit C and a landing that changed one file
- **WHEN** the watch prebuilds the new commit
- **THEN** its build starts from a copy of C's, compiles only the changed file and its dependents, runs under `nice -n 19` and `ionice -c3`, and is made read-only
