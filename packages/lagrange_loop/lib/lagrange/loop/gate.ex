defmodule Lagrange.Loop.Gate do
  @moduledoc """
  The run's check (`coding-loop/FR-003`): `mix gatehouse.run GATE --base
  BASE --json` in the worktree with `GATEHOUSE_ACTOR=agent`, read into the
  blocking findings the coder may see (file, line, message and the step's
  fix). A failing `test_integrity` or `readonly` step marks the check as
  gaming. A run that ended `environment` (the machine: a full disk, a read-only
  file system, Docker down; exit 75, `testing/FR-1059`) carries the kind and
  no finding of its own, for the runner to wait on and not send to a coder.
  The run waits at most 60 minutes for a heavy-run seat
  (`GATEHOUSE_HEAVY_WAIT_MS`, `coding-loop/FR-012`) and ends `heavy_run` when
  the wait runs out.
  """
  @moduledoc tier: :internal

  alias Lagrange.Loop.Worktree

  @blocking ~w(failed blocked)
  @gaming ~w(test_integrity readonly)
  @tail 20
  @heavy_wait :timer.minutes(60)

  @type finding :: %{
          step: String.t(),
          file: String.t() | nil,
          line: integer() | nil,
          message: String.t(),
          fix: String.t() | nil
        }
  @type check :: %{
          log: Path.t() | nil,
          exit: non_neg_integer(),
          duration_ms: non_neg_integer(),
          passed: boolean(),
          gaming: boolean(),
          findings: [finding()],
          failing: [String.t()],
          environment: :disk | :read_only | :docker | :heavy_run | :unknown | nil,
          tree: String.t()
        }

  @doc """
  Runs `gate` in `dir` against `base`. Option `:command` replaces the
  `mix gatehouse.run` argv head (a test passes a script); `:env` adds the
  loop's `GATEHOUSE_*` context variables.
  `:log_dir` and `:run` place the output file (`coding-loop/FR-263`).
  """
  @spec check(Path.t(), String.t(), String.t(), keyword()) :: check()
  def check(dir, gate, base, opts \\ []) do
    [exe | head] = Keyword.get(opts, :command, ["mix", "gatehouse.run"])
    tree = Worktree.snapshot_tree(dir)

    started = System.monotonic_time(:millisecond)

    {out, status} =
      System.cmd(exe, head ++ [gate, "--base", base, "--json"],
        cd: dir,
        env: [
          {"GATEHOUSE_ACTOR", "agent"},
          {"GATEHOUSE_LOOP", "1"},
          {"MIX_ENV", "test"},
          {"CLAUDECODE", nil},
          {"GATEHOUSE_HEAVY_WAIT_MS", Integer.to_string(@heavy_wait)}
          | Keyword.get(opts, :env, [])
        ],
        stderr_to_stdout: true
      )

    log = write_log(out, gate, tree, opts)
    check = parse(out, status)

    check
    |> Map.update!(:findings, fn found -> Enum.map(found, &Map.put(&1, :log, log)) end)
    |> Map.merge(%{
      tree: tree,
      exit: status,
      duration_ms: System.monotonic_time(:millisecond) - started,
      log: log
    })
  end

  defp write_log(out, gate, tree, opts) do
    dir = Keyword.get(opts, :log_dir) || Path.join(System.tmp_dir!(), "lagrange-gates")
    run = opts |> Keyword.get(:run, "") |> to_string() |> String.slice(0, 8)
    stem = Enum.join(Enum.reject([run, gate, String.slice(tree, 0, 7)], &(&1 == "")), "-")

    with :ok <- File.mkdir_p(dir),
         path = fresh(dir, stem),
         :ok <- File.write(path, out) do
      path
    else
      _ -> nil
    end
  end

  defp fresh(dir, stem) do
    Enum.find_value(0..9999, fn n ->
      path = Path.join(dir, stem <> if(n == 0, do: "", else: "-#{n}") <> ".log")
      if !File.exists?(path), do: path
    end)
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

    environment = environment(steps, status)

    findings =
      if findings == [] and status != 0 and environment == nil,
        do: [
          %{
            step: "gate",
            file: nil,
            line: nil,
            message:
              "the gate failed (exit #{status}) and named no finding; its last #{@tail} lines:\n" <>
                tail(out),
            fix: nil
          }
        ],
        else: findings

    %{
      passed: status == 0 and failing == [],
      gaming: Enum.any?(failing, &(&1["name"] in @gaming)),
      findings: findings,
      failing: Enum.map(failing, & &1["name"]),
      environment: environment
    }
  end

  defp tail(out),
    do:
      out |> String.trim_trailing() |> String.split("\n") |> Enum.take(-@tail) |> Enum.join("\n")

  @kinds %{
    "disk" => :disk,
    "read-only" => :read_only,
    "docker" => :docker,
    "heavy_run" => :heavy_run
  }
  @tempfail 75

  defp environment(steps, status) do
    named = Enum.find_value(steps, &(&1["status"] == "environment" && &1["kind"]))

    cond do
      named -> Map.get(@kinds, named, :unknown)
      status == @tempfail -> :unknown
      true -> nil
    end
  end

  defp step_findings(%{"findings" => [_ | _] = findings}), do: findings
  defp step_findings(step), do: [%{"message" => "#{step["name"]} #{step["status"]}"}]
end
