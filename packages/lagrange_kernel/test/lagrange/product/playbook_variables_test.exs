defmodule Lagrange.Product.PlaybookVariablesTest do
  @moduledoc "The generated playbook and the name table agree (`deployment/FR-122`)."
  # Sync: node_global, app_env -- the doctor's `Declaration.load!/0` writes a persistent term and the product is app env.
  use ExUnit.Case, async: false

  import LagrangeTestKit.Config, only: [with_config: 2]
  import LagrangeTestKit.Env, only: [with_env: 1]

  alias Lagrange.Platform.Application, as: PlatformApplication
  alias Lagrange.Product.Declaration
  alias Lagrange.Product.Names

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defmodule Settings do
    @moduledoc false
    @behaviour Lagrange.Extension

    @impl Lagrange.Extension
    def config_keys do
      [
        {:lagrange_kernel, __MODULE__,
         [
           needed: [
             type: :string,
             variable: "LAGRANGE_FR122_NEEDED",
             required_in: [:prod],
             former: ["FR122_OLD", "<APP>_FR122_NEEDED"]
           ],
           test_only: [type: :string, variable: "LAGRANGE_FR122_TEST", not_in: [:prod]],
           fixed: [type: :atom, default: :held]
         ]}
      ]
    end
  end

  defmodule Product do
    @moduledoc false
    use Lagrange.Product, otp_app: :lagrange_kernel

    identity do
      name("FR-122")
      currency(:usd)
    end

    extensions do
      extension(Lagrange.Product.PlaybookVariablesTest.Settings)
    end
  end

  defp written(root) do
    File.mkdir_p!(Path.join(root, "ops"))
    File.write!(Path.join(root, "ops/host.exs"), inspect(%{release: "demo"}))

    root
    |> LagrangeHost.load()
    |> LagrangeHost.Playbook.derive(
      root,
      [],
      LagrangeHost.Playbook.package_dirs(),
      [],
      Names.variables(Product)
    )
    |> Map.fetch!("group_vars/all/extensions.yml")
    |> YamlElixir.read_from_string!()
  end

  describe "deployment/FR-122/S1" do
    @describetag scenario: "deployment/FR-122/S1"

    @tag subject: "deployment/FR-122/S1"
    test "the playbook writes the table's variables and marks each required one", %{tmp_dir: root} do
      vars = written(root)
      rows = Names.table(Product).rows

      table =
        rows |> Enum.filter(&(&1.variable && :prod not in &1.not_in)) |> Enum.map(& &1.variable)

      assert Enum.sort(vars["lagrange_env_variables"]) == table |> Enum.uniq() |> Enum.sort()
      assert "LAGRANGE_FR122_NEEDED" in vars["lagrange_env_variables"]
      refute "LAGRANGE_FR122_TEST" in vars["lagrange_env_variables"]

      for row <- rows, :prod in row.required_in, :prod not in row.not_in do
        assert row.variable in vars["lagrange_env_required_variables"]
      end
    end

    @tag subject: "deployment/FR-122/S1/every-platform-setting-is-lagrange-or-a"
    test "every platform setting is LAGRANGE_ or a name the ecosystem already holds" do
      ecosystem =
        ~w(DATABASE_URL POOL_SIZE ECTO_IPV6 SECRET_KEY_BASE PHX_HOST PORT PHX_SERVER) ++
          ~w(UNISENDER_GO_API_KEY UNISENDER_GO_ENDPOINT)

      for %{variable: variable} <- Names.variables(Product),
          not String.starts_with?(variable, "LAGRANGE_") do
        assert variable in ecosystem
      end
    end

    @tag subject: "deployment/FR-122/S1/a-former-name-resolves-against-the-produ"
    test "a former name resolves against the product's app, naming no product in the package",
         %{tmp_dir: root} do
      renames = written(root)["lagrange_env_renames"]

      assert %{"old" => "FR122_OLD", "new" => "LAGRANGE_FR122_NEEDED"} in renames

      assert %{"old" => "LAGRANGE_KERNEL_FR122_NEEDED", "new" => "LAGRANGE_FR122_NEEDED"} in renames
      assert %{"old" => "LAGRANGE_KERNEL_ADMIN_HOST", "new" => "LAGRANGE_ADMIN_HOST"} in renames
    end
  end

  describe "deployment/FR-122/S2" do
    @describetag scenario: "deployment/FR-122/S2"

    setup do
      on_exit(fn -> Declaration.load!() end)
      with_config(:lagrange_kernel, product: Product)
      :ok
    end

    defp former_names,
      do: Enum.find(PlatformApplication.diagnose(), &(&1.check == "former_names"))

    @tag subject: "deployment/FR-122/S2"
    test "the doctor names a former name and its replacement, never its value" do
      with_env([{"FR122_OLD", "a-value-to-keep-out-of-the-log"}])

      assert %{status: :warn, fix: fix} = former_names()
      assert fix =~ "FR122_OLD is a former name; set LAGRANGE_FR122_NEEDED"
      refute fix =~ "a-value-to-keep-out-of-the-log"
    end

    @tag subject: "deployment/FR-122/S2/a-blank-former-name-is-no-stray"
    test "a blank former name is no stray" do
      with_env([{"FR122_OLD", ""}, {"LAGRANGE_KERNEL_FR122_NEEDED", nil}])
      fix = former_names().fix || ""

      refute fix =~ "FR122_OLD"
    end
  end
end
