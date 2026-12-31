defmodule Gatehouse.OpenSpec.AshVerifySettingsTest.Catalog.Item do
  @moduledoc false
  use Ash.Resource, domain: Gatehouse.OpenSpec.AshVerifySettingsTest.Catalog

  attributes do
    uuid_primary_key(:id)
    attribute(:label, :string, allow_nil?: false, public?: true)
    attribute(:status, :atom, constraints: [one_of: [:open, :closed]], default: :open)
  end

  identities do
    identity(:one_label, [:label],
      pre_check_with: Gatehouse.OpenSpec.AshVerifySettingsTest.Catalog
    )
  end

  actions do
    defaults([:read])

    create :open do
      accept([:label])
      argument(:seed, :string, allow_nil?: false)
    end
  end
end

defmodule Gatehouse.OpenSpec.AshVerifySettingsTest.Catalog do
  @moduledoc false
  use Ash.Domain, validate_config_inclusion?: false

  resources do
    resource(Gatehouse.OpenSpec.AshVerifySettingsTest.Catalog.Item)
  end
end

defmodule Gatehouse.OpenSpec.AshVerifySettingsTest do
  # protects: a product configures mix gatehouse.openspec.ash_verify under openspec: [ash_verify:], the defaults name no product, and the DSL facts are read from the configured domains (verification/FR-1077)
  use ExUnit.Case, async: true

  alias Gatehouse.OpenSpec.AshVerify
  alias Gatehouse.OpenSpec.AshVerifySettingsTest.Catalog
  alias Gatehouse.OpenSpec.TreeFixture

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @item "resource:Gatehouse.OpenSpec.AshVerifySettingsTest.Catalog.Item"

  def catalog_domains, do: [Catalog]

  describe "settings/1" do
    @tag scenario: "verification/FR-1077/S1"
    test "the product's keys are used and its probes merge over the defaults", %{tmp_dir: tmp} do
      TreeFixture.config(tmp,
        trees: ["apps"],
        ash_verify: [
          domains: {__MODULE__, :catalog_domains, []},
          app: "shop",
          capabilities: %{"printer" => true, "docker" => false},
          solo_task: "shop.solo",
          parallel: true
        ]
      )

      settings = AshVerify.settings(tmp)

      assert AshVerify.domains(settings) == [Catalog]
      assert settings[:app] == "shop"
      assert settings[:solo_task] == "shop.solo"
      assert settings[:parallel] == true
      assert settings[:trees] == ["apps"]
      assert settings[:openspec] == Path.join(tmp, "openspec")
      assert settings[:capabilities]["printer"] == true
      assert settings[:capabilities]["docker"] == false
      assert settings[:capabilities]["systemd"] == AshVerify.default_capabilities()["systemd"]
    end

    @tag scenario: "verification/FR-1077/S2"
    test "with nothing set the domains are the ash_codegen projects' and the app is the root",
         %{tmp_dir: tmp} do
      TreeFixture.put(
        tmp,
        ".gatehouse.exs",
        inspect(
          extensions: [Gatehouse.OpenSpec],
          ash_codegen: [projects: [{".", :gatehouse_openspec_shop}]]
        )
      )

      settings = AshVerify.settings(tmp)

      assert AshVerify.domains(settings) == [Catalog]
      assert settings[:app] == nil
      assert settings[:solo_task] == nil
      assert settings[:parallel] == false
      assert settings[:capabilities] == AshVerify.default_capabilities()
    end

    test "an unknown key is refused", %{tmp_dir: tmp} do
      TreeFixture.config(tmp, ash_verify: [domain: [Catalog]])
      assert_raise ArgumentError, ~r/unknown keys \[:domain\]/, fn -> AshVerify.settings(tmp) end
    end

    test "the default probes read no product's environment" do
      for {_name, probe} <- AshVerify.default_capabilities() do
        refute match?({System, :get_env, _}, probe)
      end
    end
  end

  describe "the DSL facts of the configured domains" do
    test "attributes, identities, actions, arguments, tenancy and policies" do
      actual = AshVerify.state(domains: [Catalog])

      assert %{"type" => "Ash.Type.String", "allow_nil" => false, "public" => true} =
               actual["#{@item}/attribute:label"]

      assert %{"default" => ":open", "constraints" => %{"one_of" => "[:closed, :open]"}} =
               actual["#{@item}/attribute:status"]

      assert actual["#{@item}/identity:one_label"] == %{
               "keys" => ["label"],
               "nils_distinct" => true,
               "where" => nil
             }

      assert %{"type" => "create", "arguments" => ["seed"], "accept" => ["label"]} =
               actual["#{@item}/action:open"]

      assert actual["#{@item}/action:open/argument:seed"] == %{
               "type" => "Ash.Type.String",
               "allow_nil" => false,
               "constraints" => %{"allow_empty?" => "false", "trim?" => "true"},
               "min" => nil,
               "max" => nil
             }

      assert actual["#{@item}/multitenancy"]["strategy"] == "nil"
      assert actual["#{@item}/policies"] == %{"count" => 0}
    end

    test "a contract written from the DSL grades 0 against it" do
      contract = %{
        "version" => 1,
        "resources" => [
          %{
            "module" => "Gatehouse.OpenSpec.AshVerifySettingsTest.Catalog.Item",
            "multitenancy" => %{"strategy" => "none"},
            "attributes" => [
              %{"name" => "label", "type" => ":string", "allow_nil?" => false, "public?" => true},
              %{
                "name" => "status",
                "type" => ":atom",
                "default" => ":open",
                "constraints" => %{"one_of" => [":open", ":closed"]}
              }
            ],
            "identities" => [%{"name" => "one_label", "keys" => ["label"]}],
            "actions" => [
              %{
                "name" => "open",
                "type" => "create",
                "accept" => ["label"],
                "arguments" => [%{"name" => "seed", "type" => ":string", "allow_nil?" => false}]
              }
            ]
          }
        ]
      }

      actual = AshVerify.state(domains: [Catalog])

      assert {%{"remaining_work" => []}, 0} =
               AshVerify.evaluate("t", contract, actual, actual, capabilities: %{})
    end
  end

  describe "grade/3" do
    @contract """
    version: 1
    requires: [printer]
    resources:
      - module: Gatehouse.OpenSpec.AshVerifySettingsTest.Catalog.Item
        attributes:
          - name: label
    scenarios:
      - id: fixture-shop/FR-1/S1
        test: contract/item_test.exs
    """

    defp graded(tmp, printer) do
      TreeFixture.config(tmp,
        ash_verify: [domains: [Catalog], capabilities: %{"printer" => printer}]
      )

      TreeFixture.change(tmp, "add-item", %{
        "contract.yaml" => @contract,
        "contract/item_test.exs" => ""
      })

      me = self()

      runner = fn args, opts ->
        send(me, {:ran, args})
        {_, report} = List.keyfind(opts[:env], "LOOP_REPORT", 0)
        file = Enum.find(args, &String.ends_with?(&1, ".exs"))

        File.write!(
          report,
          "test\tT\tt\tpassed\t-\tfixture-shop/FR-1/S1\t#{file}\nsummary\t1\t0\t0\t0\t0\tCOMPLETE\n"
        )

        {"", 0}
      end

      AshVerify.grade("add-item", AshVerify.settings(tmp), runner: runner)
    end

    test "runs the scenarios against the configured domains and records the grade",
         %{tmp_dir: tmp} do
      assert {%{"satisfied" => satisfied}, 0} = graded(tmp, true)
      assert "scenario:fixture-shop/FR-1/S1" in satisfied
      assert_received {:ran, ["test" | _]}

      assert JSON.decode!(File.read!(Path.join(tmp, ".loop/runs/add-item.scenarios.json"))) ==
               %{"fixture-shop/FR-1/S1" => "passed"}
    end

    test "a capability the product's probe denies is exit 3 and runs nothing", %{tmp_dir: tmp} do
      assert {%{"missing_capabilities" => ["printer"]}, 3} = graded(tmp, false)
      refute_received {:ran, _}
    end
  end
end
