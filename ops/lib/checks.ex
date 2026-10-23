defmodule Ops.Checks do
  @moduledoc "Axonn's own checks as `Gatehouse.Check` modules (D7)."

  @doc "`rows` of `%{file:, line:, detail:}` as findings of `rule`, files relative to `root`."
  def findings(rows, rule, root) do
    for row <- rows do
      %Gatehouse.Finding{
        rule: rule,
        file: row.file && Path.relative_to(row.file, root),
        line: row[:line],
        message: row.detail
      }
    end
  end
end

defmodule Ops.GateAnswers.Check do
  @moduledoc "Literal answers no gate declares, and raw `Gates.decide` calls (`testing/FR-034`)."
  @behaviour Gatehouse.Check

  @impl true
  def findings(root) do
    files = root |> Ops.GateAnswers.test_files() |> Enum.filter(&File.exists?/1)
    answers = Ops.GateAnswers.findings(files, index: Ops.GateAnswers.index_root(root))

    raw =
      for call <- Ops.GateAnswers.decide_calls(root),
          not Ops.GateAnswers.decide_allowed?(call.file),
          do:
            Map.put(
              %{call | file: Path.join(root, call.file)},
              :detail,
              "calls Gates.decide; answer through the kit's answer/2,3"
            )

    Ops.Checks.findings(answers ++ raw, "gate_answers", root)
  end
end

defmodule Ops.TestPutEnv.Check do
  @moduledoc "Tests that set the whole run's environment (`testing/FR-039`, `testing/FR-049`)."
  @behaviour Gatehouse.Check

  @impl true
  def findings(root) do
    root
    |> Ops.TestPutEnv.test_files()
    |> Ops.TestPutEnv.findings()
    |> Ops.Checks.findings("test_put_env", root)
  end
end

defmodule Ops.JourneyActs.Check do
  @moduledoc "Journeys whose acts miss a browser or a registered hook (`verification/FR-062`)."
  @behaviour Gatehouse.Check

  @impl true
  def findings(root) do
    []
    |> Ops.JourneyActs.findings()
    |> Ops.Checks.findings("journey_acts", root)
  end
end

defmodule Ops.PackageSurface.Check do
  @moduledoc "Each package's surface past its baseline and ceiling, reported (`platform/FR-040`, `testing/FR-059`)."
  @behaviour Gatehouse.Check

  @impl true
  def blocking?, do: false

  @impl true
  def findings(root) do
    for package <- Ops.PackageSurface.packages(root),
        uses = Ops.PackageSurface.uses(Ops.PackageSurface.consumer_roots(package, root), package),
        problem <- Ops.PackageSurface.problems(package, uses) do
      %Gatehouse.Finding{
        rule: "package_surface",
        file: Path.relative_to(package, root),
        message: problem
      }
    end
  end
end

defmodule Ops.SkillBudget.Check do
  @moduledoc """
  Model-invoked skill descriptions stay within 560 words, and the router
  names every user-invoked skill and is user-invoked itself.
  """
  @behaviour Gatehouse.Check

  @ceiling 560
  @router ".claude/skills/axonn/SKILL.md"

  @doc "The word ceiling on model-invoked skill descriptions."
  def ceiling, do: @ceiling

  @impl true
  def findings(root) do
    skills = Enum.flat_map(skill_dirs(root), &inventory/1)
    router = File.read!(Path.join(root, @router))
    {model, user} = Enum.split_with(skills, &(&1.invocation == :model))
    loaded = model |> Enum.map(& &1.words) |> Enum.sum()

    budget =
      if loaded > @ceiling do
        top =
          model
          |> Enum.sort_by(& &1.words, :desc)
          |> Enum.map_join(", ", &"#{&1.name} #{&1.words}")

        [
          finding(
            nil,
            "model-invoked descriptions total #{loaded} words, past #{@ceiling}: #{top}"
          )
        ]
      else
        []
      end

    unlisted =
      for skill <- user,
          skill.name != "axonn",
          not String.contains?(router, skill.name),
          do:
            finding(
              Path.relative_to(skill.file, root),
              "user-invoked skill #{skill.name} is not named by #{@router}"
            )

    typed =
      if Regex.match?(~r/^disable-model-invocation: true$/m, router),
        do: [],
        else: [
          finding(@router, "the router is model-invoked; give it disable-model-invocation: true")
        ]

    budget ++ unlisted ++ typed
  end

  @doc "Each skill under `dir` as `%{name:, file:, words:, invocation:}`."
  def inventory(dir) do
    for file <- dir |> Path.join("*/SKILL.md") |> Path.wildcard() |> Enum.sort(),
        [_, head] <- [Regex.run(~r/\A---\n(.*?)\n---/s, File.read!(file))],
        [_, description] <- [Regex.run(~r/^description:\s*(.*?)(?=\n[a-zA-Z_-]+:|\z)/sm, head)] do
      %{
        name: file |> Path.dirname() |> Path.basename(),
        file: file,
        words: description |> String.split() |> length(),
        invocation:
          if(Regex.match?(~r/^disable-model-invocation:\s*true\s*$/m, head),
            do: :user,
            else: :model
          )
      }
    end
  end

  defp skill_dirs(root) do
    local = Path.join(root, ".claude/settings.local.json")

    plugin =
      with {:ok, text} <- File.read(local),
           {:ok, %{"extraKnownMarketplaces" => %{"pawl" => %{"source" => %{"path" => path}}}}} <-
             JSON.decode(text),
           dir = Path.join(path, "plugin/skills"),
           true <- File.dir?(dir) do
        [dir]
      else
        _ -> []
      end

    [Path.join(root, ".claude/skills") | plugin]
  end

  defp finding(file, message),
    do: %Gatehouse.Finding{rule: "skill_budget", file: file, message: message}
end
