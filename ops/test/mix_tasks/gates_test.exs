defmodule Ops.GatesTest do
  @moduledoc """
  Axonn's gate lists in `Ops.Gates`: a fix on every step, the order of
  `precommit` and `prepush`, and the generated table in `docs/agents/gates.md`.
  """
  use ExUnit.Case, async: true

  @root Path.expand("../../..", __DIR__)

  alias Ops.Gates

  defp lists, do: Gatehouse.Table.lists(Gates.tables())

  @tag subject: "Ops.Gates/every-real-step-declares-fix"
  test "every real step declares a fix, and no mechanical fix touches a ceiling or baseline" do
    for {_gate, steps} <- lists(), step <- steps do
      assert step.fix != nil, "#{step.name} declares no fix"

      with {:run, command} <- step.fix do
        refute command =~ ~r/ceiling|baseline|\.tsv/,
               "#{step.name}'s mechanical fix `#{command}` writes a ceiling"
      end
    end
  end

  @tag subject: "Ops.Gates/docs-hold-table-lists-produce"
  test "the docs hold the table the lists produce" do
    doc = File.read!(Path.join(@root, "docs/agents/gates.md"))
    assert Gatehouse.Table.check(lists(), doc, Gates.tables()) == :ok
  end

  @tag subject: "Ops.Gates/precommit-keeps-steps-order-prepush"
  test "precommit keeps its steps in order, and prepush runs them whole before the suites" do
    precommit = Enum.map(Gates.list(:precommit), & &1.name)

    assert precommit ==
             ~w(compile deps.unlock format assets.stale vendor_tailwind app_release design.lint lint.comments lint.template_comments
                  gettext canvas_editor source_rules shellcheck ansible_lint prewarm_lock skill_budget package_tests product_tests quarantine flow_steps gate_answers test_put_env journey_acts lint.examples lint.tautology domain_graph reference_layers context_exports boundary_opt_outs boundary.packages package_surface rule_tests effects.check
                  axonn.observability.check lint.max_runs lint.untested_actions usage_rules ash_codegen migrations.check openspec.ash.sync)

    prepush = Gates.list(:prepush)
    seen = self()
    scoped = %{hd(Enum.filter(prepush, & &1.scope)) | run: &send(seen, {:argv, &1}), needs: []}
    assert [%{status: :ok}] = Gatehouse.Gates.run([scoped])
    assert_received {:argv, []}

    refute Gatehouse.Table.table(
             %{precommit: [], prepush: prepush, openspec_check: [], nightly: [], live: []},
             Gates.tables()
           ) =~
             "| diff |"

    [affected | _] = Enum.drop_while(prepush, &(&1.name != "affected_platform"))
    assert "openspec.check" in affected.needs
    assert "lint.comments" in affected.needs
  end

  @tag subject: "Ops.Gates/isolation-and-security-steps-declare-their-guard"
  test "the isolation and security steps declare what they guard" do
    guarded =
      for step <- Gates.list(:prepush), step.guards, into: %{}, do: {step.name, step.guards}

    assert guarded == %{
             "source_rules" => :security,
             "sandbox.prewarm_audit" => :security,
             "sobelow" => :security,
             "affected_platform" => :isolation,
             "affected_product" => :isolation
           }
  end

  @tag subject: "Ops.Gates/prepush-runs-no-test-after-a-failed-check"
  test "prepush runs no test once a static check has failed" do
    prepush = Gates.list(:prepush)
    static = Enum.take_while(prepush, &(&1.name != "test_system"))

    for name <-
          ~w(test_system package_repeat product_repeat affected_platform affected_product test.quarantine) do
      step = Enum.find(prepush, &(&1.name == name))
      assert Enum.all?(static, &(&1.name in step.needs)), name
    end

    assert ["compile" | _] = Enum.map(static, & &1.name)
    assert "sobelow" in Enum.map(static, & &1.name)
  end

  @tag subject: "Ops.Gates/verification-fr-055-skills-step"
  test "verification/FR-055 the skills step checks the sync and fixes by running it" do
    step = Enum.find(Gates.list(:precommit), &(&1.name == "usage_rules"))

    assert Gatehouse.Planner.scoped?(step)
    assert step.command == "usage_rules.sync --check"
    assert step.fix == {:run, "mix usage_rules.sync --yes"}
    assert "usage_rules" in Enum.map(Gates.list(:prepush), & &1.name)
  end
end
