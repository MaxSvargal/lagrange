defmodule Lagrange.Loop.Gate do
  @moduledoc """
  The run's check (`coding-loop/FR-003`): `mix gatehouse.run GATE --base
  BASE --json` in the worktree with `GATEHOUSE_ACTOR=agent`, read into the
  blocking findings the coder may see (file, line, message and the step's
  fix). A failing `test_integrity` or `readonly` step marks the check as
  gaming. A run that ended `environment` (the machine: a full disk, a read-only
  file system, Docker down; exit 75, `testing/FR-1059`) carries the kind and
  no finding of its own, for the runner to wait on and not send to a coder.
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
          optional(:fix) => String.t(),
          passed: boolean(),
          gaming: boolean(),
          findings: [finding()],
          failing: [String.t()],
          environment: :disk | :read_only | :docker | :unreachable | :unknown | nil,
          tree: String.t()
        }

  @doc """
  Runs `gate` in `dir` against `base`. Option `:command` replaces the
  `mix gatehouse.run` argv head (a test passes a script); `:env` adds the
  loop's `GATEHOUSE_*` context variables. With `:host` the command runs in
  `dir` on that ssh destination (`:ssh` replaces the `ssh` executable), its
  output and exit status read as a local run's; a host ssh cannot reach
  ends the check `environment: :unreachable` with the command to fix it,
  and nothing runs here instead.
  """
  @spec check(Path.t(), String.t(), String.t(), keyword()) :: check()
  def check(dir, gate, base, opts \\ []) do
    [exe | head] = Keyword.get(opts, :command, ["mix", "gatehouse.run"])
    tree = Worktree.snapshot_tree(dir)

    env = [
      {"GATEHOUSE_ACTOR", "agent"},
      {"GATEHOUSE_LOOP", "1"},
      {"MIX_ENV", "test"},
      {"CLAUDECODE", nil}
      | Keyword.get(opts, :env, [])
    ]

    argv = [exe | head ++ [gate, "--base", base, "--json"]]

    case run(argv, dir, env, opts[:host], opts) do
      {:unreachable, out} -> unreachable(opts[:host], out) |> Map.put(:tree, tree)
      {out, status} -> out |> parse(status) |> Map.put(:tree, tree)
    end
  end

  @doc """
  Wraps `check` so every call runs on the profile's `verify_host`; a
  profile without one gives `check` back.
  """
  @spec on_host((Path.t(), String.t(), String.t(), keyword() -> check()), map() | nil) ::
          (Path.t(), String.t(), String.t(), keyword() -> check())
  def on_host(check, %{verify_host: host}) when is_binary(host),
    do: fn dir, gate, base, opts ->
      check.(dir, gate, base, Keyword.put_new(opts, :host, host))
    end

  def on_host(check, _profile), do: check

  @doc "The remote shell line that runs `argv` in `dir` under `env`."
  @spec remote(Path.t(), [{String.t(), String.t() | nil}], [String.t()]) :: String.t()
  def remote(dir, env, argv) do
    env = env |> Enum.reverse() |> Enum.uniq_by(&elem(&1, 0)) |> Enum.reverse()
    unset = for {name, nil} <- env, do: ["-u", name]
    set = for {name, value} when is_binary(value) <- env, do: name <> "=" <> value

    "cd #{word(dir)} && " <>
      Enum.map_join(["env" | List.flatten(unset)] ++ set ++ argv, " ", &word/1)
  end

  @ssh_failed 255

  defp run([exe | args], dir, env, nil, _opts),
    do: System.cmd(exe, args, cd: dir, env: env, stderr_to_stdout: true)

  defp run(argv, dir, env, host, opts) do
    ssh = Keyword.get(opts, :ssh, "ssh")
    args = ["-o", "BatchMode=yes", "-o", "ConnectTimeout=10", host, remote(dir, env, argv)]

    case System.cmd(ssh, args, stderr_to_stdout: true) do
      {out, @ssh_failed} -> {:unreachable, out}
      result -> result
    end
  end

  defp unreachable(host, out) do
    said = out |> String.trim() |> String.split("\n") |> List.last()

    %{
      passed: false,
      gaming: false,
      findings: [],
      failing: [],
      environment: :unreachable,
      fix:
        "the verify host #{host} did not answer (#{said}); make `ssh -o BatchMode=yes #{host} true` " <>
          "succeed, or remove verify_host from the host profile to verify here"
    }
  end

  defp word(word) do
    if Regex.match?(~r/\A[A-Za-z0-9_.\/@:=+,-]+\z/, word),
      do: word,
      else: "'" <> String.replace(word, "'", "'\\''") <> "'"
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
            message: "the gate failed (exit #{status}) and named no finding",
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

  @kinds %{"disk" => :disk, "read-only" => :read_only, "docker" => :docker}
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
