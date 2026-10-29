defmodule Mix.Tasks.OldNamesUpgradeTest do
  @moduledoc "`platform/FR-080`: a pin bump rewrites the product's old framework names."
  # Sync: node_global -- Igniter's project build disturbs the shared Mix and code state the async suites read.
  use ExUnit.Case, async: false

  import Igniter.Test

  defp project do
    test_project(
      files: %{
        "services.env" => "# pins\nAXONN_POSTGRES_VERSION=18.6\nLAGRANGE_CADDY_VERSION=2.10\n",
        "ops/ansible/inventory/group_vars/all.yml" => """
        axonn_release_name: reelsberry
        axonn_slot_table: "{{ axonn_release_name }}_slots"
        reelsberry_web_root: apps/axonn_web
        """,
        "ops/host/product.env" => "AXONN_ROOT=/opt/reelsberry\nAXONN_DB_HOST=127.0.0.1\n",
        "ops/caddy/Caddyfile" => "on_demand_tls {\n  ask {$AXONN_ASK_ENDPOINT}\n}\n"
      }
    )
  end

  defp upgrade(igniter), do: Igniter.compose_task(igniter, "lagrange_kernel.upgrade", ~w(old new))

  defp content(igniter, path),
    do: igniter.rewrite |> Rewrite.source!(path) |> Rewrite.Source.get(:content)

  describe "platform/FR-080/S1" do
    @describetag scenario: "platform/FR-080/S1"

    @tag subject: "platform/FR-080/S1"
    test "one upgrade moves the product's copy" do
      igniter = upgrade(project())

      assert content(igniter, "services.env") =~ "\nLAGRANGE_POSTGRES_VERSION=18.6\n"

      assert content(igniter, "ops/ansible/inventory/group_vars/all.yml") == """
             lagrange_release_name: reelsberry
             lagrange_default_slot_table: "{{ lagrange_release_name }}_slots"
             reelsberry_web_root: apps/axonn_web
             """

      assert content(igniter, "ops/host/product.env") ==
               "LAGRANGE_ROOT=/opt/reelsberry\nAXONN_DB_HOST=127.0.0.1\n"

      assert content(igniter, "ops/caddy/Caddyfile") =~ "{$LAGRANGE_ASK_ENDPOINT}"
    end
  end

  describe "platform/FR-080/S2" do
    @describetag scenario: "platform/FR-080/S2"

    @tag subject: "platform/FR-080/S2"
    test "a second run changes nothing" do
      project()
      |> upgrade()
      |> apply_igniter!()
      |> upgrade()
      |> assert_unchanged()
    end
  end

  describe "platform/FR-080/S3" do
    @describetag scenario: "platform/FR-080/S3"

    test "uppercase framework names in Ansible move and the frozen names stay" do
      igniter =
        test_project(
          files: %{
            "services.env" => "AXONN_POSTGRES_VERSION=18.6\n",
            "ops/ansible/site.yml" => """
            - hosts: all
              vars:
                pins: "{{ lookup('file', 'services.env') | regex_findall('(?m)^(AXONN_[A-Z0-9_]+)=(.*)$') }}"
                postgres: "{{ lagrange_pin['AXONN_POSTGRES_VERSION'] }}"
                serve: "{{ lookup('env', 'AXONN_SERVE_USER') }}"
                db: "{{ lookup('env', 'AXONN_DB_HOST') }}"
                escrow: "{{ lookup('env', 'AXONN_SANDBOX_DB_PASSWORD') }}"
                names: "{{ [{'name': item or axonn_release_name}] | map(attribute='name') }}"
            """,
            "ops/ansible/templates/product.env.j2" => "AXONN_ROOT={{ axonn_root }}\n",
            "ops/ansible/molecule/default/molecule.yml" => "platforms:\n  - name: axonn-lima\n"
          }
        )
        |> upgrade()

      site = content(igniter, "ops/ansible/site.yml")
      assert site =~ "regex_findall('(?m)^(LAGRANGE_[A-Z0-9_]+)=(.*)$')"
      assert site =~ "lagrange_pin['LAGRANGE_POSTGRES_VERSION']"
      assert site =~ "lookup('env', 'LAGRANGE_SERVE_USER')"
      assert site =~ "lookup('env', 'AXONN_DB_HOST')"
      assert site =~ "lookup('env', 'AXONN_SANDBOX_DB_PASSWORD')"
      assert site =~ "item or lagrange_release_name}]"

      assert content(igniter, "ops/ansible/templates/product.env.j2") ==
               "LAGRANGE_ROOT={{ lagrange_root }}\n"

      assert content(igniter, "ops/ansible/molecule/default/molecule.yml") =~
               "name: lagrange-lima"
    end
  end

  describe "deployment/FR-053/S3" do
    @describetag scenario: "deployment/FR-053/S3"
    @describetag :tmp_dir

    test "the upgrade drops the pins the framework holds and names the overrides", %{
      tmp_dir: checkout
    } do
      File.write!(
        Path.join(checkout, "services.env"),
        "# pins\nLAGRANGE_POSTGRES_VERSION=18.6\nLAGRANGE_CADDY_VERSION=2.10\n"
      )

      igniter =
        test_project(
          files: %{
            "services.env" => "LAGRANGE_POSTGRES_VERSION=18.6\nLAGRANGE_CADDY_VERSION=2.11\n"
          }
        )
        |> Lagrange.Product.Upgrade.drop_framework_pins(checkout)

      assert content(igniter, "services.env") == "LAGRANGE_CADDY_VERSION=2.11\n"
      assert Enum.any?(igniter.notices, &(&1 =~ "LAGRANGE_CADDY_VERSION=2.11"))

      same =
        test_project(files: %{"services.env" => "# mine\nLAGRANGE_POSTGRES_VERSION=18.6\n"})
        |> Lagrange.Product.Upgrade.drop_framework_pins(checkout)

      assert "services.env" in same.rms
    end
  end

  describe "deployment/FR-095/S6" do
    @describetag scenario: "deployment/FR-095/S6"

    test "a generated playbook puts its check in the precommit gate" do
      igniter =
        test_project(
          files: %{
            "ops/ansible/site.yml" =>
              "# Generated by `mix lagrange.host.playbook`\n- hosts: all\n",
            ".gatehouse.exs" =>
              "[gates: [precommit: [:compile, {:test_hygiene, LagrangeGen.TestHygiene.Check}]]]\n"
          }
        )
        |> Lagrange.Product.Upgrade.gate_host_playbook()

      assert content(igniter, ".gatehouse.exs") =~
               ~s({:"host playbook", Mix.Tasks.Lagrange.Host.Playbook})

      igniter
      |> apply_igniter!()
      |> Lagrange.Product.Upgrade.gate_host_playbook()
      |> assert_unchanged()
    end
  end

  @tag subject:
         "Mix.Tasks.LagrangeKernel.Upgrade/renames-ansible-templates-past-the-old-names-step"
  test "a product already past the first old-names step gets its Ansible templates moved" do
    LagrangeTestKit.Env.with_env(LAGRANGE_PATH: Path.expand("../../../../..", __DIR__))

    igniter =
      test_project(
        files: %{
          "ops/ansible/templates/product.env.j2" =>
            "PORT={{ axonn_slot_table.a.port_base }}\n{% for name in axonn_secrets %}{% endfor %}\n"
        }
      )
      |> Igniter.compose_task("lagrange_kernel.upgrade", ~w(7d6c603b HEAD))

    assert content(igniter, "ops/ansible/templates/product.env.j2") ==
             "PORT={{ lagrange_default_slot_table.a.port_base }}\n" <>
               "{% for name in lagrange_secrets %}{% endfor %}\n"
  end

  @product """
  defmodule Test.Product do
    use Lagrange.Product

    extensions do
      extension(Lagrange.Storage.Extension)
    end
  end
  """

  @tag subject: "Lagrange.Product.Upgrade.leave_out_defaults/2/names-the-omitted-defaults"
  test "the default extensions a product's section omits go into its leaves_out" do
    defaults = [Lagrange.Billing.Extension, Lagrange.Storage.Extension]

    igniter =
      test_project(files: %{"lib/test/product.ex" => @product})
      |> Lagrange.Product.Upgrade.leave_out_defaults(defaults)

    assert content(igniter, "lib/test/product.ex") =~
             ~r/extensions do\n\s+extension\(Lagrange.Storage.Extension\)\n\s+leaves_out\(\[Lagrange.Billing.Extension\]\)\n\s+end/

    assert Enum.any?(igniter.notices, &(&1 =~ "Lagrange.Billing.Extension"))

    igniter
    |> apply_igniter!()
    |> Lagrange.Product.Upgrade.leave_out_defaults(defaults)
    |> assert_unchanged()

    test_project(
      files: %{
        "lib/test/product.ex" => String.replace(@product, ~r/\n  extensions do.*?end\n/s, "\n")
      }
    )
    |> Lagrange.Product.Upgrade.leave_out_defaults(defaults)
    |> assert_unchanged()
  end

  @tag subject: "Lagrange.Product.Upgrade.leave_out_defaults/2/reads-lib-products-only"
  test "a product module a test file defines stays out of the leaves_out step" do
    igniter =
      test_project(
        files: %{
          "lib/test/product.ex" => @product,
          "test/checkout_test.exs" => """
          defmodule Test.CheckoutTest do
            use ExUnit.Case

            defmodule Product do
              use Lagrange.Product
            end
          end
          """
        }
      )
      |> Lagrange.Product.Upgrade.leave_out_defaults([Lagrange.Billing.Extension])

    assert content(igniter, "lib/test/product.ex") =~ "leaves_out([Lagrange.Billing.Extension])"
    assert content(igniter, "test/checkout_test.exs") =~ ~r/use Lagrange.Product\n\s+end/
    refute Enum.any?(igniter.notices, &(&1 =~ "Test.CheckoutTest.Product"))
  end

  @tag subject: "Mix.Tasks.LagrangeKernel.Upgrade/gates-the-playbook-only-before-cd5f4856"
  test "the playbook gate step runs from before its commit and skips from past it" do
    LagrangeTestKit.Env.with_env(LAGRANGE_PATH: Path.expand("../../../../..", __DIR__))

    files = %{
      "ops/ansible/site.yml" => "# Generated by `mix lagrange.host.playbook`\n- hosts: all\n",
      ".gatehouse.exs" => "[gates: [precommit: [:compile]]]\n"
    }

    upgrade = fn from ->
      test_project(files: files)
      |> Igniter.compose_task("lagrange_kernel.upgrade", [from, "HEAD"])
    end

    assert content(upgrade.("cd5f4856~1"), ".gatehouse.exs") =~
             "Mix.Tasks.Lagrange.Host.Playbook"

    assert_unchanged(upgrade.("cd5f4856"), ".gatehouse.exs")
  end
end
