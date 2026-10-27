defmodule Mix.Tasks.Openspec.CheckWiringTest do
  @moduledoc """
  Where each gate runs, read out of the files that decide it.

  Four paths run gates: a commit (`precommit`), a push to a feature branch
  and a push to trunk (`.githooks/pre-push`), and one iteration of the loop
  (`.loop/conf.sh`'s gate table). Each path is expanded to its flat step list,
  aliases resolved, and two things hold over it:

    * no step runs twice on one path, so a second run is a cost with no catch;
    * every check `research.md`'s `decisions` keeps runs on at least one path,
      so a step deleted from a list cannot stop running silently.

  The process checks run through `mix openspec.check`: once on a feature-branch
  push, and once on a trunk push, inside `prepush`. The product checks run in
  `precommit`. Presence is asserted per check and never as a count, so adding
  a gate needs no warning here.
  """
  use ExUnit.Case, async: true
  # guards: gate wiring: each gate path runs openspec.check once and no step twice
  use ExUnitProperties

  @root Path.expand("../../..", __DIR__)

  defp alias_body(name) do
    [_, body] =
      @root |> Path.join("mix.exs") |> File.read!() |> String.split("#{name}: [", parts: 2)

    body |> String.split("\n      ]", parts: 2) |> hd()
  end

  @tag subject: "Mix.Tasks.Openspec.Check/verify-runs-openspec-check"
  test "verify runs openspec.check" do
    assert alias_body("verify") =~ ~s("openspec.check"),
           "`verify` in mix.exs no longer runs `openspec.check`."
  end

  @tag subject: "Mix.Tasks.Openspec.Check/prepush-runs-openspec-check"
  test "prepush runs openspec.check" do
    assert "openspec.check" in Enum.map(gates(:prepush), &entry/1),
           "`Ops.Gates.list(:prepush)` no longer runs `openspec.check`."
  end

  @tag subject: "Mix.Tasks.Openspec.Check/each-push-runs-openspec-check"
  test "each push runs openspec.check exactly once" do
    for path <- [:non_trunk_push, :trunk_push] do
      runs = Enum.count(paths()[path], &(&1 == "openspec.check"))
      assert runs == 1, "#{path} runs `openspec.check` #{runs} times."
    end
  end

  @tag subject: "Mix.Tasks.Openspec.Check/no-step-runs-twice-any"
  property "no step runs twice on any gate path" do
    check all(path <- member_of(Map.keys(paths()))) do
      assert duplicates(paths()[path]) == [],
             "#{path} runs #{inspect(duplicates(paths()[path]))} more than once."
    end
  end

  # The property above is only as good as `duplicates/1`: a step inserted a
  # second time anywhere on any path must be named.
  @tag subject: "Mix.Tasks.Openspec.Check/step-repeated-anywhere-path-named"
  property "a step repeated anywhere on a path is named" do
    check all(
            path <- member_of(Map.keys(paths())),
            steps = paths()[path],
            from <- integer(0..(length(steps) - 1)),
            at <- integer(0..length(steps))
          ) do
      step = Enum.at(steps, from)
      assert step in duplicates(List.insert_at(steps, at, step))
    end
  end

  # `research.md` table `decisions`: every row marked `keep` or `diff-scope`
  # that a gate runs. `openspec.ash.verify` is kept and run by hand.
  @kept [
    "ops/scripts/shellcheck.sh",
    "compile --warnings-as-errors",
    "deps.unlock --check-unused",
    "format --check-formatted",
    "openspec.ash.sync",
    "openspec.ash.sync --check",
    "openspec.check",
    "mix sobelow --skip --exit medium, in apps/axonn and each package",
    "test.affected",
    "verify.change"
  ]

  for step <- @kept do
    @tag subject: "Mix.Tasks.Openspec.Check/gate-path-runs-#{step}"
    test "a gate path runs #{step}" do
      assert Enum.any?(paths(), fn {_path, steps} -> unquote(step) in steps end),
             "no gate path runs `#{unquote(step)}` any more."
    end
  end

  for gate <- ["openspec.ash.sync --check"] do
    @tag subject: "Mix.Tasks.Openspec.Check/precommit-still-runs-#{gate}"
    test "precommit still runs #{gate}" do
      assert unquote(gate) in paths().commit,
             "`#{unquote(gate)}` is no longer in `Ops.Gates.list(:precommit)`."
    end
  end

  # Each diff-scoped step runs scoped on a commit and whole on trunk.
  for {scoped, whole} <- [
        {"format", "format --check-formatted"},
        {"assets.stale", "axonn_web.assets.stale"},
        {"vendor_tailwind", "design.vendor_tailwind --check"},
        {"design.lint", "design.lint"},
        {"lint.comments", "lint.comments"},
        {"gettext", "gettext.extract --check-up-to-date"},
        {"domain_graph", "ops.domain_graph --check"},
        {"reference_layers", "ops.reference_layers --check"},
        {"usage_rules", "usage_rules.sync --check"},
        {"shellcheck", "ops/scripts/shellcheck.sh"},
        {"ansible_lint", "ops/scripts/ansible-lint.sh"},
        {"prewarm_lock", "lagrange_gen.prewarm.lock"},
        {"skill_budget", "skill_budget"}
      ] do
    @tag subject: "Mix.Tasks.Openspec.Check/#{scoped}-runs-diff-precommit-whole"
    test "#{scoped} runs on the diff in precommit and whole in prepush" do
      assert Enum.any?(
               gates(:precommit),
               &(&1.name == unquote(scoped) and Gatehouse.Planner.scoped?(&1))
             ),
             "precommit no longer runs `#{unquote(scoped)}` on the diff."

      assert unquote(whole) in paths().trunk_push,
             "prepush no longer runs `#{unquote(whole)}` over the whole tree."
    end
  end

  # A tier no lane turns on runs nowhere: CI cannot start a job.
  for switch <- [
        ~s(["--only", "machine_global:true"]),
        ~s({"AXONN_REQUIRE_BROWSER", "1"}),
        ~s({"AXONN_A11Y", "1"}),
        ~s({"AXONN_SOAK", "1"})
      ] do
    @tag subject: "Mix.Tasks.Openspec.Check/prepush-s-suite-step-turns-#{switch}"
    test "prepush's suite step turns on #{switch}" do
      [_, lanes] =
        @root
        |> Path.join("ops/lib/lanes.ex")
        |> File.read!()
        |> String.split("def base_lanes do")

      assert lanes =~ unquote(switch),
             "no lane in Ops.Lanes sets #{unquote(switch)} any more."
    end
  end

  # A new name here is a new tolerated failure: the direction this does not move.
  @tag subject: "Mix.Tasks.Openspec.Check/openspec-validity-check-tolerates-nothing"
  test "the OpenSpec validity check tolerates nothing" do
    assert Gatehouse.OpenSpec.settings()[:tolerated_invalid] == []
  end

  # -- the four paths ---------------------------------------------------------

  defp duplicates(steps) do
    steps
    |> Enum.frequencies()
    |> Enum.filter(fn {_step, n} -> n > 1 end)
    |> Enum.map(&elem(&1, 0))
  end

  defp paths do
    aliases = aliases()
    {common, trunk, non_trunk} = hook_branches()
    expand = fn steps -> Enum.flat_map(steps, &expand(&1, aliases)) end

    %{
      commit: expand.(["precommit"]),
      non_trunk_push: expand.(common ++ non_trunk),
      trunk_push: expand.(common ++ trunk),
      loop: expand.(loop_gates())
    }
  end

  defp expand("gatehouse.run precommit", _aliases), do: Enum.map(gates(:precommit), &entry/1)
  defp expand("gatehouse.run prepush", _aliases), do: Enum.map(gates(:prepush), &entry/1)

  defp expand(step, aliases) do
    case Map.fetch(aliases, step) do
      {:ok, steps} -> Enum.flat_map(steps, &expand(&1, aliases))
      :error -> [step]
    end
  end

  # `precommit` and `prepush` run `Ops.Gates`'s lists; a step is its command, or its name.
  defp gates(name) do
    apply(Ops.Gates, :list, [name])
  end

  defp entry(step), do: step.command || step.name

  # `mix.exs`'s `aliases/0`, read as code: each entry a string, or a function
  # capture rendered as written (`&check_frozen_corpus/1`).
  defp aliases do
    {:ok, ast} = @root |> Path.join("mix.exs") |> File.read!() |> Code.string_to_quoted()

    {_, body} =
      Macro.prewalk(ast, nil, fn
        {:defp, _, [{:aliases, _, _}, [do: body]]} = node, nil -> {node, body}
        node, acc -> {node, acc}
      end)

    Map.new(body, fn {name, steps} ->
      {Atom.to_string(name), Enum.map(steps, &render/1)}
    end)
  end

  defp render(step) when is_binary(step), do: step
  defp render(step), do: Macro.to_string(step)

  # `.githooks/pre-push`: the commands before the trunk test run on every
  # push, then the trunk branch or the other one.
  defp hook_branches do
    lines =
      @root
      |> Path.join(".githooks/pre-push")
      |> File.read!()
      |> String.split("\n")
      |> Enum.map(&String.trim/1)
      |> Enum.reject(&(&1 == "" or String.starts_with?(&1, "#")))

    {common, [_if | rest]} = Enum.split_while(lines, &(not (&1 =~ ~r/^if \[ "\$targets_trunk"/)))
    {trunk, ["else" | rest]} = Enum.split_while(rest, &(&1 != "else"))
    {non_trunk, _} = Enum.split_while(rest, &(&1 != "fi"))
    {hook_steps(common), hook_steps(trunk), hook_steps(non_trunk)}
  end

  defp hook_steps(lines) do
    Enum.flat_map(lines, fn line ->
      cond do
        match = Regex.run(~r/^(?:exec\s+)?mix\s+(.+)$/, line) -> [Enum.at(match, 1)]
        match = Regex.run(~r/^(bash\s+[^|;]+?)\s*(\|\||;|$)/, line) -> [Enum.at(match, 1)]
        true -> []
      end
    end)
  end

  # `.loop/conf.sh`'s gate table, column four: a `mix` command or a runner
  # function (`@name`). The exclusivity gate runs no step of its own.
  defp loop_gates do
    conf = @root |> Path.join(".loop/conf.sh") |> File.read!()
    [_, table] = String.split(conf, "pawl_gates() {\n  cat <<'EOF'\n", parts: 2)
    [table, _] = String.split(table, "\nEOF", parts: 2)

    table
    |> String.split("\n", trim: true)
    |> Enum.flat_map(fn row ->
      case row |> String.split("|") |> Enum.at(3) |> String.trim() do
        "mix " <> command -> [command]
        "@pawl_derived_write" -> ["openspec.ash.sync"]
        "@gate_scoped" -> ["verify.change"]
        "@pawl_exclusive" -> []
      end
    end)
  end
end
