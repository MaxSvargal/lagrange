defmodule Mix.Tasks.Gatehouse.Run do
  use Boundary, classify_to: Gatehouse
  @shortdoc "Runs a gate's steps"
  @moduledoc """
  Runs the steps of the gate `.gatehouse.exs` names under `gates:`.

      mix gatehouse.run precommit   # the steps the diff reaches
      mix gatehouse.run precommit --all   # every step, whatever the diff
      mix gatehouse.run prepush     # every step, skipping those passed since the last green run
      mix gatehouse.run precommit --base develop   # the diff checks compare against develop
      mix gatehouse.run precommit --json   # one JSON line per step result, as each lands
      mix gatehouse.run precommit --tree SHA   # the staged tree SHA, as the pre-commit hook judges it

  `--base REF` is the ref the diff checks compare against, over `base:` in `.gatehouse.exs`
  (`verification/FR-1005`); `--since REF` scopes a gate by the paths changed since REF
  (`verification/FR-1180`, `testing/FR-9182`). Each `--json` line holds the step's `name`, its `status`, its
  `findings` (`file`, `line`, `message`, read from the step's message), the step's `fix` and its
  `owner`, `agent` or `person`, who clears its red (`gates/FR-035`); a step the memory hold turns
  red prints a second line. A step that ended `environment` adds its `kind` (`disk`, `read-only`, `docker`, `deps` or `heavy_run`), and the run exits 75 (`testing/FR-1059`).

  `--publish REMOTE` pushes a prepush's verdict on its tree, red or green, to REMOTE as
  `refs/verdicts/prepush/<tree>` (`testing/FR-2078`, `Gatehouse.Verdict`).

  `--tree SHA` judges the staged tree SHA for the `pre-commit` hook (`testing/FR-1344`,
  `Gatehouse.CommitGate`): a verdict that stands on it decides, else the steps run in the checkout
  when its working tree is SHA and in a shadow worktree at SHA otherwise, and the verdict is
  recorded, red included.

  A run goes on past a red step or lane (`testing/FR-1832`); `--stop-at-first-red`, as
  `GATEHOUSE_KEEP_GOING=0`, stops it there. Each red is said at once on stderr as
  `gatehouse: red STEP: LINE` and appended to `.gatehouse/reds.jsonl`, which the run empties at
  its start (`testing/FR-1833`).

  It prints a summary and raises naming each failed or skipped step.
  """
  use Mix.Task

  @switches [
    all: :boolean,
    base: :string,
    since: :string,
    json: :boolean,
    tree: :string,
    stop_at_first_red: :boolean,
    publish: :string
  ]
  @at ~r/^\s*(?:\[[^\]]+\]\s+)?(?<file>[^\s:]+):(?<line>\d+)(?::\d+)?:?\s*(?<message>.*)$/
  @listed ~r/^\s*(?:\*\s+(?<file>\S+)|(?<path>\/\S+))\s*$/
  @ansi ~r/\e\[[0-9;]*m/
  @named ~r/^\s*(?<file>[^\s:]+\.[A-Za-z0-9]+): (?<message>.+)$/

  @impl Mix.Task
  def run(args) do
    Gatehouse.Ceiling.start()

    case OptionParser.parse(args, strict: @switches) do
      {opts, [gate], []} ->
        if opts[:stop_at_first_red], do: Gatehouse.Reds.stop_at_first_red()
        printing = if opts[:json], do: [on_result: &print/1], else: []
        gate_opts = Keyword.take(opts, [:all, :base, :since, :json, :publish]) ++ printing

        if opts[:publish] && gate != "prepush",
          do: Mix.raise("--publish pushes a prepush verdict and takes the prepush gate only")

        Gatehouse.Gates.stoppable(gate, fn -> run_gate(gate, opts[:tree], gate_opts) end)

      _other ->
        Mix.raise(
          "usage: mix gatehouse.run GATE [--all] [--base REF] [--since REF] [--json] [--tree SHA] [--stop-at-first-red] [--publish REMOTE]"
        )
    end
  end

  defp run_gate(gate, nil, opts),
    do: Gatehouse.Gates.main(String.to_atom(gate), Gatehouse.Config.read(), opts)

  defp run_gate("precommit", tree, opts),
    do: Gatehouse.CommitGate.run(tree, Gatehouse.Config.read(), opts)

  defp run_gate(_gate, _tree, _opts),
    do: Mix.raise("--tree judges a staged tree and takes the precommit gate only")

  defp print(%Gatehouse.Result{step: step, status: status, message: message, kind: kind} = result) do
    row = %{
      name: step.name,
      status: Atom.to_string(status),
      owner: Atom.to_string(result.owner),
      findings: findings(message),
      fix: Gatehouse.Gates.fix_text(step.fix)
    }

    Mix.shell().info(JSON.encode!(if kind, do: Map.put(row, :kind, kind_name(kind)), else: row))
  end

  defp kind_name(kind), do: Gatehouse.Environment.label(kind)

  @doc false
  def findings(message) when message in [nil, ""], do: []

  def findings(message) do
    plain = String.replace(message, @ansi, "")

    case Enum.flat_map(String.split(plain, "\n"), &finding/1) do
      [] -> [%{file: nil, line: nil, message: String.trim(plain)}]
      found -> found
    end
  end

  defp finding(line) do
    cond do
      at = located(@at, line) ->
        [%{file: at["file"], line: String.to_integer(at["line"]), message: at["message"]}]

      listed = Regex.named_captures(@listed, line) ->
        file = Path.relative_to(listed["file"] <> listed["path"], Gatehouse.Config.root())
        [%{file: file, line: nil, message: "not formatted"}]

      named = located(@named, line) ->
        [%{file: named["file"], line: nil, message: named["message"]}]

      true ->
        []
    end
  end

  defp located(regex, line) do
    case Regex.named_captures(regex, line) do
      %{"file" => file} = captures -> if path?(file), do: captures
      nil -> nil
    end
  end

  # ⚠️ A log timestamp (`07:55:11.819`) holds no letter, and ExUnit's progress dots glued
  # to test output (`...environment: broken`) are no path.
  defp path?(file), do: file =~ ~r/[A-Za-z]/ and not (file =~ ~r/\A\.\.(?!\/)/)
end
