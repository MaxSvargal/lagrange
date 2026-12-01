import Config

# The data options of the suite's start (`testing/FR-1636`): `LagrangeTestKit.start_platform/1` reads
# them, and mounts the derived suites of every domain of `ash_domains` unless `derived: false` says no.
config :lagrange_test_kit, LagrangeTestKit,
  migrations:
    Enum.map(
      ~w(lagrange_kernel/priv/repo lagrange_billing/priv/repo lagrange_storage/priv/repo
         lagrange_model_access/priv/repo lagrange_engine/priv/repo lagrange_observability/priv/repo
         lagrange_kernel/dev/standalone lagrange_kernel/test/support),
      &Path.expand("../../#{&1}/migrations", __DIR__)
    ),
  oban: [queues: [commands: 1]]

# `Lagrange.Engine` is dropped: its derived examples fail on correct behaviour today. The kit
# builds `Thread` and `Run` actions as an actor with no standing in the generated tenant (`fork`,
# `open`, `rename` answer forbidden, `request` and `admit_house` get an invalid input), and
# `Profiles.Layer.publish` fails on a generated `subject`. It returns when the draft
# `make-the-derived-suites-pass-the-domains-the-platform-drops` lands (`testing/FR-1636`).
config :lagrange_test_kit, LagrangeTestKit,
  domains: [except: [Lagrange.Engine]],
  reason:
    "the kit builds Thread and Run actions for an actor with no standing and Profiles.Layer.publish with an invalid subject; see the draft make-the-derived-suites-pass-the-domains-the-platform-drops"
