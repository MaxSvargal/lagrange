defmodule Gatehouse.OpenSpec.AshVerifyTest do
  # protects: the exit grade of mix gatehouse.openspec.ash_verify and its precedence 3 > 2 > 1 > 0, scope creep against the baseline, and capabilities (verification/FR-1070, FR-1071)
  use ExUnit.Case, async: true

  alias Gatehouse.OpenSpec.AshVerify

  @resource "Shop.Catalog.Item"
  @none %{}

  defp actual(overrides \\ %{}) do
    Map.merge(
      %{
        "resource:#{@resource}/attribute:label" => %{
          "type" => "Ash.Type.String",
          "allow_nil" => true,
          "public" => true
        },
        "resource:#{@resource}/multitenancy" => %{"strategy" => "nil"}
      },
      overrides
    )
  end

  defp contract(attributes) do
    %{
      "version" => 1,
      "resources" => [
        %{"module" => @resource, "domain" => "Shop.Catalog", "attributes" => attributes}
      ]
    }
  end

  defp grown(key \\ "resource:#{@resource}/attribute:sneaky"),
    do: actual(%{key => %{"type" => "Ash.Type.String"}})

  defp code(contract, actual, baseline, opts \\ []),
    do: contract |> evaluate(actual, baseline, opts) |> elem(1)

  defp result(contract, actual, baseline, opts \\ []),
    do: contract |> evaluate(actual, baseline, opts) |> elem(0)

  defp evaluate(contract, actual, baseline, opts),
    do:
      AshVerify.evaluate(
        "t",
        contract,
        actual,
        baseline,
        Keyword.put_new(opts, :capabilities, @none)
      )

  describe "exit 0, the contract is satisfied" do
    test "an attribute the DSL declares" do
      assert code(contract([%{"name" => "label", "operation" => "added"}]), actual(), actual()) ==
               0
    end

    test "a contract pinning type and nullability that both match" do
      contract = contract([%{"name" => "label", "type" => ":string", "allow_nil?" => true}])
      assert code(contract, actual(), actual()) == 0
    end

    test "an unpinned field is not an implied constraint" do
      assert code(contract([%{"name" => "label"}]), actual(), actual()) == 0
    end
  end

  describe "exit 3, a contract that states nothing" do
    test "no resources and no scenarios" do
      assert code(%{"version" => 1}, actual(), actual()) == 3
      assert code(%{"version" => 1, "resources" => []}, actual(), actual()) == 3
      assert result(%{"version" => 1}, actual(), actual())["states_nothing"]
    end

    test "a resource naming a module and nothing under it" do
      assert code(
               %{"version" => 1, "resources" => [%{"module" => @resource}]},
               actual(),
               actual()
             ) == 3
    end

    test "one claim, or one scenario, is enough to grade" do
      refute result(contract([%{"name" => "label"}]), actual(), actual())["states_nothing"]

      contract = %{
        "version" => 1,
        "scenarios" => [%{"id" => "c/r/S1", "test" => "contract/x_test.exs"}]
      }

      opts = [scenario_verdicts: %{"c/r/S1" => :passed}]
      refute result(contract, actual(), actual(), opts)["states_nothing"]
      assert code(contract, actual(), actual(), opts) == 0
    end
  end

  describe "exit 1, remaining work" do
    @tag scenario: "verification/FR-1070/S1"
    test "an attribute the contract declares and the DSL does not, named by its derived id" do
      contract = contract([%{"name" => "never_built", "operation" => "added"}])
      assert code(contract, actual(), actual()) == 1

      %{"remaining_work" => [item]} = result(contract, actual(), actual())
      assert item["criterion"] == "resource:#{@resource}/attribute:never_built"
      assert item["reason"] =~ "not declared in the DSL"
    end

    test "a type, a nullability or a removal that does not match" do
      assert code(contract([%{"name" => "label", "type" => ":integer"}]), actual(), actual()) == 1

      assert code(contract([%{"name" => "label", "allow_nil?" => false}]), actual(), actual()) ==
               1

      assert code(contract([%{"name" => "label", "operation" => "removed"}]), actual(), actual()) ==
               1
    end
  end

  describe "exit 2, scope creep" do
    test "an attribute added that the contract never declared" do
      assert code(contract([%{"name" => "label"}]), grown(), actual()) == 2
    end

    test "a declared addition is not creep" do
      key = "resource:#{@resource}/attribute:wanted"
      assert code(contract([%{"name" => "wanted"}]), grown(key), actual()) == 0
    end

    @tag scenario: "verification/FR-1070/S2"
    test "scope creep outranks remaining work" do
      contract = contract([%{"name" => "never_built"}])
      assert %{"remaining_work" => [_]} = result(contract, grown(), actual())
      assert code(contract, grown(), actual()) == 2
    end

    test "with no baseline creep is unknown, and graded only under --strict" do
      contract = contract([%{"name" => "label"}])

      assert %{"scope_creep_known" => false, "scope_creep" => []} =
               result(contract, actual(), nil)

      assert code(contract, actual(), nil) == 0
    end

    @tag scenario: "verification/FR-1070/S4"
    test "--strict with no baseline is exit 2" do
      assert code(contract([%{"name" => "label"}]), actual(), nil, strict: true) == 2
    end
  end

  describe "another change's keys" do
    test "a key another contract claims is reported, named, and not creep" do
      key = "resource:#{@resource}/attribute:theirs"
      foreign = [foreign_claims: %{key => ["other-change"]}]

      assert %{"scope_creep" => [], "scope_creep_foreign" => [item]} =
               result(contract([%{"name" => "label"}]), grown(key), actual(), foreign)

      assert item["criterion"] == key
      assert item["claimed_by"] == ["other-change"]
      assert code(contract([%{"name" => "label"}]), grown(key), actual(), foreign) == 0
    end

    test "a key nobody claims is still creep" do
      foreign = [foreign_claims: %{"resource:#{@resource}/attribute:unrelated" => ["elsewhere"]}]
      assert code(contract([%{"name" => "label"}]), grown(), actual(), foreign) == 2
    end

    test "every key under a module another contract adds is theirs, listed or not" do
      key = "resource:Shop.Catalog.Review/attribute:never_listed"
      foreign = [foreign_claims: %{{:module, "Shop.Catalog.Review"} => ["reviews-first"]}]

      assert %{"scope_creep" => [], "scope_creep_foreign" => [item]} =
               result(contract([%{"name" => "label"}]), grown(key), actual(), foreign)

      assert item["claimed_by"] == ["reviews-first"]
    end

    test "a module this contract also names is not absorbed" do
      foreign = [foreign_claims: %{{:module, @resource} => ["someone-else"]}]
      assert code(contract([%{"name" => "label"}]), grown(), actual(), foreign) == 2
    end

    test "creep and another change's work are separated, not merged" do
      theirs = "resource:#{@resource}/attribute:theirs"
      mine = "resource:#{@resource}/attribute:sneaky"
      both = actual(%{theirs => %{}, mine => %{}})

      result =
        result(contract([%{"name" => "label"}]), both, actual(),
          foreign_claims: %{theirs => ["x"]}
        )

      assert Enum.map(result["scope_creep"], & &1["criterion"]) == [mine]
      assert Enum.map(result["scope_creep_foreign"], & &1["criterion"]) == [theirs]
    end
  end

  describe "a kind of key the baseline predates" do
    test "under a module the contract does not name, it is reported and not creep" do
      key = "resource:Shop.Accounts.Account/identity:unique_slug"
      grown = actual(%{key => %{"keys" => ["slug"]}})

      assert %{"scope_creep" => [], "scope_creep_vocabulary" => [item]} =
               result(contract([%{"name" => "label"}]), grown, actual())

      assert item["kind"] == "identity"
      assert code(contract([%{"name" => "label"}]), grown, actual()) == 0
    end

    test "only under this contract's own modules, it is creep" do
      grown = actual(%{"resource:#{@resource}/identity:one_per_set" => %{"keys" => ["label"]}})
      assert code(contract([%{"name" => "label"}]), grown, actual()) == 2
    end

    test "a kind the baseline holds is creep as before" do
      assert code(
               contract([%{"name" => "label"}]),
               grown("resource:Shop.Accounts.Account/attribute:sneaky"),
               actual()
             ) == 2
    end
  end

  describe "capabilities" do
    test "a required capability whose probe says no outranks a satisfied contract" do
      contract = Map.put(contract([%{"name" => "label"}]), "requires", ["browser"])

      for probe <- [false, {Map, :get, [%{}, :x]}, fn -> "" end] do
        opts = [capabilities: %{"browser" => probe}]
        assert code(contract, actual(), actual(), opts) == 3
        assert result(contract, actual(), actual(), opts)["missing_capabilities"] == ["browser"]
      end
    end

    @tag scenario: "verification/FR-1071/S1"
    test "a name no probe answers for is exit 3 and named unknown" do
      contract = Map.put(contract([%{"name" => "label"}]), "requires", ["quantum-annealer"])
      opts = [capabilities: AshVerify.default_capabilities()]

      assert code(contract, actual(), actual(), opts) == 3

      assert %{"unknown_capabilities" => ["quantum-annealer"], "missing_capabilities" => []} =
               result(contract, actual(), actual(), opts)
    end

    @tag scenario: "verification/FR-1071/S2"
    test "a product probe that answers is graded as usual" do
      contract = Map.put(contract([%{"name" => "never_built"}]), "requires", ["browser"])
      opts = [capabilities: %{"browser" => {Function, :identity, ["1"]}}]

      assert %{"missing_capabilities" => [], "unknown_capabilities" => []} =
               result(contract, actual(), actual(), opts)

      assert code(contract, actual(), actual(), opts) == 1
    end

    test "the defaults probe binaries, the OS and the host marker, and read no env var" do
      assert AshVerify.default_capabilities() |> Map.keys() |> Enum.sort() ==
               ~w(docker gitlab-runner linux production-host sandbox_exec systemd)

      for {_name, {m, f, a}} <- AshVerify.default_capabilities(),
          do: refute({m, f} == {System, :get_env}, "#{inspect(a)}")
    end
  end

  describe "scenarios beside the claims" do
    defp with_scenario(verdict) do
      {%{"version" => 1, "scenarios" => [%{"id" => "c/r/S1", "test" => "contract/x_test.exs"}]},
       [scenario_verdicts: %{"c/r/S1" => verdict}]}
    end

    test "a passing scenario is satisfied, a failing one remaining work naming why" do
      {contract, opts} = with_scenario(:passed)
      assert code(contract, actual(), actual(), opts) == 0
      assert "scenario:c/r/S1" in result(contract, actual(), actual(), opts)["satisfied"]

      {contract, opts} = with_scenario({:failed, "1 of 1 failed"})
      assert code(contract, actual(), actual(), opts) == 1

      assert %{
               "remaining_work" => [
                 %{"criterion" => "scenario:c/r/S1", "reason" => "1 of 1 failed"}
               ]
             } =
               result(contract, actual(), actual(), opts)
    end

    test "a declared scenario with no verdict, or an ungradeable one, is exit 3" do
      assert code(%{"version" => 1, "scenarios" => [%{"id" => "c/r/S1"}]}, actual(), actual()) ==
               3

      {contract, opts} = with_scenario({:ungradeable, "no test carries the tag"})
      assert code(contract, actual(), actual(), opts) == 3
    end

    @tag scenario: "verification/FR-1070/S3"
    test "an ungradeable key outranks scope creep, which outranks a failing scenario" do
      contract = %{
        "version" => 1,
        "resources" => [%{"module" => @resource, "attributes" => [%{"name" => "label"}]}],
        "scenarios" => [%{"id" => "c/r/S1", "test" => "contract/x_test.exs"}]
      }

      failing = [scenario_verdicts: %{"c/r/S1" => {:failed, "1 of 1 failed"}}]
      assert code(contract, grown(), actual(), failing) == 2
      assert code(Map.put(contract, "invariants", ["x"]), grown(), actual(), failing) == 3
    end

    test "an order-dependent scenario is passed, unless asked to count it as work" do
      {contract, opts} = with_scenario(:passed)
      opts = Keyword.put(opts, :order_dependent, ["c/r/S1"])

      assert %{"order_dependent" => ["scenario:c/r/S1"]} =
               result(contract, actual(), actual(), opts)

      assert code(contract, actual(), actual(), opts) == 0
      assert code(contract, actual(), actual(), [order_dependent_is_work: true] ++ opts) == 1
    end
  end

  describe "output" do
    alias Gatehouse.OpenSpec.AshVerify.Output

    test "the JSON carries the exit code, the unknown capabilities and null for no age" do
      contract = Map.put(contract([%{"name" => "label"}]), "requires", ["quantum-annealer"])
      {result, code} = evaluate(contract, actual(), actual(), [])

      assert %{
               "exit_code" => 3,
               "unknown_capabilities" => ["quantum-annealer"],
               "baseline_age_days" => nil
             } = JSON.decode!(Output.json(result, code))
    end

    test "a person reads why it halted, and the suggested tasks when asked" do
      contract = Map.put(contract([%{"name" => "never_built"}]), "requires", ["quantum-annealer"])
      {result, code} = evaluate(contract, actual(), actual(), [])
      lines = Output.lines(result, code, emit_tasks: true)

      assert {:error, "  ? quantum-annealer"} in lines
      assert Enum.any?(lines, &match?({:info, "- [ ] 1. Satisfy `resource:" <> _}, &1))
    end
  end
end
