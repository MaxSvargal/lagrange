defmodule Mix.Tasks.ExtensionUpgradeTest do
  @moduledoc "The package upgraders move a product across the framework's renames (`platform/FR-075`)."
  # Sync: node_global -- Igniter's project build disturbs the shared Mix and code state the async suites read.
  use ExUnit.Case, async: false

  import Igniter.Test

  @caller """
  defmodule Test.Sender do
    alias Lagrange.Effects.Run

    def send(input), do: Lagrange.Effects.enqueue(input, Lagrange.Effects.Workers.RunEffect)
    def runs, do: Run.list()
  end
  """

  @config """
  import Config

  config :lagrange_platform, Lagrange.Effects, retention_days: 7
  config :lagrange_platform, :tenant_content_domains, [Test.Notes]
  config :lagrange_platform, product: Test.Product, tenant_content_domains: [Test.Notes]
  config :lagrange_platform, Lagrange.Storage.Objects, bucket: "b"
  config :lagrange_platform, Lagrange.Billing.Rates, rates: []
  config :lagrange_platform, sales_contact_url: "https://example.com"
  """

  @runtime """
  import Config

  config :lagrange_resource, effects_outbox: Lagrange.Effects.Outbox
  root = Application.fetch_env!(:lagrange_platform, Lagrange.Storage.Filesystem)[:root]
  """

  defp project do
    test_project(
      files: %{
        "lib/test/sender.ex" => @caller,
        "config/config.exs" => @config,
        "config/runtime.exs" => @runtime
      }
    )
  end

  defp upgrade(igniter, from \\ "old", to \\ "new") do
    Enum.reduce(~w(lagrange_kernel lagrange_storage lagrange_billing), igniter, fn package,
                                                                                   igniter ->
      Igniter.compose_task(igniter, "#{package}.upgrade", [from, to])
    end)
  end

  @tag subject: "Mix.Tasks.LagrangeKernel.Upgrade/renames-the-effects-modules-to-the-outbox"
  test "renames the effects modules to the outbox, each to its own module" do
    project()
    |> upgrade()
    |> assert_has_patch("lib/test/sender.ex", """
    - |  alias Lagrange.Effects.Run
    + |  alias Lagrange.Outbox.Run
    """)
    |> assert_has_patch("lib/test/sender.ex", """
    - |  def send(input), do: Lagrange.Effects.enqueue(input, Lagrange.Effects.Workers.RunEffect)
    + |  def send(input), do: Lagrange.Outbox.enqueue(input, Lagrange.Outbox.Workers.RunEffect)
    """)
    |> assert_has_patch("config/runtime.exs", """
    + |config :lagrange_resource, effects_outbox: Lagrange.Outbox
    """)
  end

  @tag subject: "Mix.Tasks.LagrangeKernel.Upgrade/moves-the-split-keys-and-drops-the-derived-one"
  test "moves storage's and billing's keys to their packages and drops tenant_content_domains" do
    igniter = upgrade(project())

    config =
      igniter.rewrite |> Rewrite.source!("config/config.exs") |> Rewrite.Source.get(:content)

    runtime =
      igniter.rewrite |> Rewrite.source!("config/runtime.exs") |> Rewrite.Source.get(:content)

    assert config =~ "config :lagrange_platform, Lagrange.Outbox, retention_days: 7"
    refute config =~ "tenant_content_domains"
    assert config =~ "config :lagrange_platform, product: Test.Product\n"
    assert config =~ "config :lagrange_storage, Lagrange.Storage.Objects"
    assert config =~ "config :lagrange_billing, Lagrange.Billing.Rates"
    assert config =~ "config :lagrange_billing, sales_contact_url:"
    assert runtime =~ "Application.fetch_env!(:lagrange_storage, Lagrange.Storage.Filesystem)"
  end

  # guards: the upgrade of a test project read the directory its suite runs in, where
  # other suites' partitions write and remove tmp files, and failed on a file gone mid-read
  @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @tag subject: "Lagrange.Product.Upgrade.run/4/test-project-reads-no-suite-directory"
  test "the upgrade of a test project reads none of the directory its suite runs in",
       %{tmp_dir: dir} do
    note = Path.join(dir, "note.md")
    source = Path.join(dir, "named.ex")
    File.write!(note, "Run lagrange.exs first.\n")
    File.write!(source, ~s|Code.eval_file("lagrange.exs")\n|)

    igniter = upgrade(project())
    said = Enum.join(igniter.notices ++ igniter.issues ++ igniter.warnings, "\n")

    refute said =~ "lagrange.exs"
    refute Enum.any?(Rewrite.sources(igniter.rewrite), &(&1.path =~ "tmp/"))
  end

  @tag subject: "Lagrange.Product.Upgrade.run/4/a-second-run-changes-nothing"
  test "a second run changes nothing" do
    project()
    |> upgrade()
    |> apply_igniter!()
    |> upgrade()
    |> assert_unchanged()
  end

  @tag subject: "Lagrange.Product.Upgrade.run/4/skips-a-step-the-old-ref-holds"
  test "a step whose commit the old ref already holds does not run" do
    repo = Path.expand("../../../../..", __DIR__)
    LagrangeTestKit.Env.with_env(LAGRANGE_PATH: repo)

    project()
    |> upgrade("HEAD", "HEAD")
    |> assert_unchanged()
  end
end
