defmodule Lagrange.Loop.Gate do
  @moduledoc """
  The run's check (`coding-loop/FR-003`): `mix gatehouse.run GATE --base
  BASE --json` in the worktree with `GATEHOUSE_ACTOR=agent`, read into the
  blocking findings the coder may see (file, line, message and the step's
  fix). A failing `test_integrity` or `readonly` step marks the check as
  gaming.
  """
  @moduledoc tier: :internal

  alias Lagrange.Loop.Worktree

  @blocking ~w(failed blocked)
  @gaming ~w(test_integrity readonly)

  @type finding :: %{
          step: String.t(),
          file: String.t() | nil,
          line: integer() | nil,
          message: String.t(),
          fix: String.t() | nil
        }
  @type check :: %{
          passed: boolean(),
          gaming: boolean(),
          findings: [finding()],
          failing: [String.t()],
          tree: String.t()
        }

  @doc """
  Runs `gate` in `dir` against `base`. Option `:command` replaces the
  `mix gatehouse.run` argv head (a test passes a script); `:env` adds the
  loop's `GATEHOUSE_*` context variables.
  """
  @spec check(Path.t(), String.t(), String.t(), keyword()) :: check()
  def check(dir, gate, base, opts \\ []) do
    [exe | head] = Keyword.get(opts, :command, ["mix", "gatehouse.run"])
    tree = Worktree.snapshot_tree(dir)

    {out, status} =
      System.cmd(exe, head ++ [gate, "--base", base, "--json"],
        cd: dir,
        env: [
          {"GATEHOUSE_ACTOR", "agent"},
          {"GATEHOUSE_LOOP", "1"},
          {"MIX_ENV", "test"},
          {"CLAUDECODE", nil}
          | Keyword.get(opts, :env, [])
        ],
        stderr_to_stdout: true
      )

    out |> parse(status) |> Map.put(:tree, tree)
  end

  @doc "The check `--json` output and exit status describe."
  @spec parse(String.t(), non_neg_integer()) :: map()
  def parse(out, status) do
    steps =
      out
      |> String.split("\n")
      |> Enum.flat_map(fn line ->
        case JSON.decode(String.trim(line)) do
          {:ok, %{"name" => _, "status" => _} = step} -> [step]
          _ -> []
        end
      end)

    failing = for %{"status" => s} = step <- steps, s in @blocking, do: step

    findings =
      for step <- failing, finding <- step_findings(step) do
        %{
          step: step["name"],
          file: finding["file"],
          line: finding["line"],
          message: finding["message"] || "",
          fix: step["fix"]
        }
      end

    findings =
      if findings == [] and status != 0,
        do: [
          %{
            step: "gate",
            file: nil,
            line: nil,
            message: "the gate failed (exit #{status}) and named no finding",
            fix: nil
          }
        ],
        else: findings

    %{
      passed: status == 0 and failing == [],
      gaming: Enum.any?(failing, &(&1["name"] in @gaming)),
      findings: findings,
      failing: Enum.map(failing, & &1["name"])
    }
  end

  defp step_findings(%{"findings" => [_ | _] = findings}), do: findings
  defp step_findings(step), do: [%{"message" => "#{step["name"]} #{step["status"]}"}]
end
