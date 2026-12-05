import Config

# The data options of the suite's start (`testing/FR-1636`): `LagrangeTestKit.start_platform/1` reads
# them, and mounts the derived suites of every domain of `ash_domains` unless `derived: false` says no.
config :lagrange_test_kit, LagrangeTestKit,
  objects: {:lagrange_storage, Lagrange.Storage.Objects},
  migrations:
    Enum.map(
      ~w(lagrange_kernel/priv/repo lagrange_storage/priv/repo lagrange_kernel/dev/standalone
         lagrange_kernel/test/support),
      &Path.expand("../../#{&1}/migrations", __DIR__)
    )

# `Lagrange.Assets` is dropped: its derived examples fail on correct behaviour today. The kit builds
# the `Asset` reserve and confirm actions and `AssetTag.read` and `detach` for an actor with no
# standing in the generated tenant (forbidden), and its matrix cells need rows the kit cannot
# seed. It returns when the draft `make-the-derived-suites-pass-the-domains-the-platform-drops`
# lands (`testing/FR-1636`).
config :lagrange_test_kit, LagrangeTestKit,
  domains: [except: [Lagrange.Assets]],
  reason:
    "the kit builds Asset reserve and confirm actions and AssetTag read and detach for an actor with no standing; see the draft make-the-derived-suites-pass-the-domains-the-platform-drops"
