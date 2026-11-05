defmodule Lagrange.Outbox.BriefMessage do
  @moduledoc false
  use Ash.Resource, domain: Lagrange.Outbox.BriefDomain, validate_domain_inclusion?: false

  attributes do
    uuid_primary_key(:id)
  end

  actions do
    defaults([:read])
    create(:enqueue)
  end
end

defmodule Lagrange.Outbox.BriefDomain do
  @moduledoc false
  use Ash.Domain, validate_config_inclusion?: false

  resources do
    resource(Lagrange.Outbox.BriefMessage)
  end
end

defmodule Lagrange.Jobs.BriefJob do
  @moduledoc false
  use Ash.Resource, domain: Lagrange.Jobs.BriefDomain, validate_domain_inclusion?: false

  attributes do
    uuid_primary_key(:id)
  end

  actions do
    defaults([:read])
  end
end

defmodule Lagrange.Jobs.BriefDomain do
  @moduledoc false
  use Ash.Domain, validate_config_inclusion?: false

  resources do
    resource(Lagrange.Jobs.BriefJob)
  end
end

defmodule Gatehouse.BriefChangeTest do
  @moduledoc """
  `mix gatehouse.brief --change <id>`: the briefs of the contexts a change's
  tasks and impact name, the doc rules on their paths and the verdict format.
  """
  use ExUnit.Case, async: true

  # protects: testing/FR-1036

  alias Gatehouse.{Brief, Step}

  defmodule Gate do
    @moduledoc false
    @behaviour Gatehouse.Gate

    def steps(:precommit) do
      [
        step("outbox.lint", "packages/lagrange_kernel/lib/lagrange/outbox/**"),
        step("worker.lint", "packages/lagrange_kernel/lib/lagrange/jobs/**")
      ]
    end

    def steps(_gate), do: []

    defp step(name, glob),
      do: %Step{name: name, paths: [glob], run: fn _ -> :ok end, fix: {:run, "mix #{name} --fix"}}
  end

  @modules [
    Lagrange.Outbox.BriefDomain,
    Lagrange.Outbox.BriefMessage,
    Lagrange.Jobs.BriefDomain,
    Lagrange.Jobs.BriefJob
  ]

  setup do
    root = Gatehouse.Fixture.write!("brief_change_project", "brief-change")
    on_exit(fn -> File.rm_rf!(root) end)
    %{root: root}
  end

  defp brief(argv, root) do
    Brief.main(argv, root, modules: @modules)
    assert_received {:mix_shell, :info, [text]}
    text
  end

  @tag scenario: "testing/FR-1036/S1"
  test "testing/FR-1036/S1 a one-context change prints that context's brief and no other's",
       %{root: root} do
    text = brief(["--change", "fixture"], root)

    assert text =~ "Outbox: layer l1, rank 1"

    assert text =~
             "Exports: Lagrange.Outbox.BriefDomain, Lagrange.Outbox.BriefMessage, Lagrange.Outbox.BriefRelay"

    assert text =~ "Lagrange.Outbox.BriefMessage: read, enqueue"

    assert text =~
             "Tests: (cd packages/lagrange_kernel && mix test test/lagrange/outbox_test.exs)"

    assert text =~ "outbox.lint (diff)"

    assert text =~ "A relay never sends a row its transaction has not committed."
    refute text =~ "Background prose"

    assert text =~ "verdicts.jsonl"
    assert text =~ "git commit --amend"

    for other <- ["Jobs", "jobs", "worker", "Worker", "Always run the gate"] do
      refute text =~ other, "the brief names #{other}"
    end
  end

  test "an unknown change names the changes there are", %{root: root} do
    assert_raise Mix.Error, ~r/no change `nowhere`; open changes: fixture/, fn ->
      brief(["--change", "nowhere"], root)
    end
  end

  test "a change naming no context's path says so", %{root: root} do
    File.write!(
      Path.join(root, "openspec/changes/fixture/tasks.md"),
      "- [ ] 1.1 Write `README.md`.\n"
    )

    File.write!(Path.join(root, "openspec/changes/fixture/proposal.md"), "## Why\n")

    text = brief(["--change", "fixture"], root)
    assert text =~ "fixture names no path under a declared context"
    refute text =~ "Outbox:"
  end
end
