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
  (`verification/FR-1005`); `--since REF` scopes a gate but `precommit` by the paths changed since
  REF (`verification/FR-1180`). Each `--json` line holds the step's `name`, its `status`, its
  `findings` (`file`, `line`, `message`, read from the step's message), the step's `fix` and its
  `owner`, `agent` or `person`, who clears its red (`gates/FR-035`); a step the memory hold turns
  red prints a second line. A step that ended `environment` adds its `kind` (`disk`, `read-only`, `docker` or `heavy_run`), and the run exits 75 (`testing/FR-1059`).

  `--tree SHA` judges the staged tree SHA for the `pre-commit` hook (`testing/FR-1344`,
  `Gatehouse.CommitGate`): a verdict that stands on it decides, else the steps run in the checkout
  when its working tree is SHA and in a shadow worktree at SHA otherwise, and the verdict is
  recorded, red included.

  On an agents-only host (`checks: :gate_host`, `Gatehouse.HeavyRun.GateHost`,
  `testing/FR-1616`) `precommit` and `prepush` run on the first remote seat by
  `Gatehouse.HeavyRun.Remote.start/4`, the seat waited on or retried as
  `GateHost.call/3` says, and exit with the seat's status; nothing runs here
  but with `GATEHOUSE_LOCAL_ONLY=1` or no seat.

  It prints a summary and raises naming each failed or skipped step.
  """
  use Mix.Task

  @switches [all: :boolean, base: :string, since: :string, json: :boolean, tree: :string]
  @at ~r/^\s*(?:\[[^\]]+\]\s+)?(?<file>[^\s:]+):(?<line>\d+)(?::\d+)?:?\s*(?<message>.*)$/
  @listed ~r/^\s*(?:\*\s+(?<file>\S+)|(?<path>\/\S+))\s*$/
  @ansi ~r/\e\[[0-9;]*m/
  @named ~r/^\s*(?<file>[^\s:]+\.[A-Za-z0-9]+): (?<message>.+)$/

  @impl Mix.Task
  def run(args) do
    Gatehouse.Ceiling.start()

    case OptionParser.parse(args, strict: @switches) do
      {opts, [gate], []} ->
        printing = if opts[:json], do: [on_result: &print/1], else: []
        gate_opts = Keyword.take(opts, [:all, :base, :since, :json]) ++ printing

        case {gate, opts[:tree]} do
          {_gate, nil} ->
            unless on_gate_host(gate),
              do: Gatehouse.Gates.main(String.to_atom(gate), Gatehouse.Config.read(), gate_opts)

          {"precommit", tree} ->
            Gatehouse.CommitGate.run(tree, Gatehouse.Config.read(), gate_opts)

          _other ->
            Mix.raise("--tree judges a staged tree and takes the precommit gate only")
        end

      _other ->
        Mix.raise(
          "usage: mix gatehouse.run GATE [--all] [--base REF] [--since REF] [--json] [--tree SHA]"
        )
    end
  end

  defp on_gate_host(gate) when gate in ["precommit", "prepush"] do
    alias Gatehouse.HeavyRun.{GateHost, Remote}
    root = Gatehouse.Config.root()

    with true <- GateHost.on?(),
         [seat | _] <- Remote.seats(root) do
      IO.puts("route #{gate}: checks: :gate_host -> #{seat.name}")

      ask = fn ->
        case Remote.start(seat, root, gate) do
          {:ran, 255} -> {:lost, "lost the connection after the run started (exit 255)"}
          {:ran, status} -> {:ran, status}
          {:refused, reason} -> {:refused, reason}
        end
      end

      case GateHost.call(seat, ask) do
        {:ran, 0} ->
          true

        {:ran, status} ->
          exit({:shutdown, status})

        {:failed, line} ->
          Mix.shell().error(line)
          exit({:shutdown, 1})
      end
    else
      _ -> false
    end
  end

  defp on_gate_host(_gate), do: false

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

  # The captures of `regex` on `line` when the file they name can be a path.
  defp located(regex, line) do
    case Regex.named_captures(regex, line) do
      %{"file" => file} = captures -> if path?(file), do: captures
      nil -> nil
    end
  end

  # A path holds a letter, and leading dots only as `./` or `../`: a log
  # timestamp (`07:55:11.819`) holds no letter, and ExUnit's progress dots
  # glued to test output (`...environment: broken`) are no path.
  defp path?(file), do: file =~ ~r/[A-Za-z]/ and not (file =~ ~r/\A\.\.(?!\/)/)
end
