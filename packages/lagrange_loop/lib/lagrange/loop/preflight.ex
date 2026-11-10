defmodule Lagrange.Loop.Preflight do
  @moduledoc """
  The checks before a change's first coder turn (`coding-loop/FR-021`):
  each change validates strictly, the base ref exists, the tools the
  settings name are on `PATH`, the coder's environment holds no variable
  `forbidden_env` matches (named, never its value), the loop's database
  answers, the checkout provides `lagrange-lane-protocol`
  (`coding-loop/FR-144`), a `critical` change has a `finish: [critical:]`
  command running `mix gatehouse.mutate`, and the finish gate passes on
  the base head in a scratch worktree, unless the base is already
  proven: it is `refs/remotes/origin/green` of the checkout or the gate's
  ledger records a pass at it (`coding-loop/FR-239`). The base is proved once
  per machine: a preflight waits for another prover of its commit and reads
  its verdict, and records its own pass in the ledger (`coding-loop/FR-260`).
  Each failed check is one reason.

  Options replace a check for a test: `:validate` (`fn root, change ->
  :ok | {:error, text} end`), `:database` (`fn -> :ok | {:error, text}
  end`), `:finish` (`fn dir -> check end`), `:prepare` (default true),
  `:waiting` (`fn line -> any end`, default `IO.puts/1`) and `:poll` (ms
  between looks at a running proof). `start.proofs` is the machine's
  directory of base proofs (`Lagrange.Loop.HostProfile.proofs_dir/1`).
  """
  @moduledoc tier: :internal

  alias Gatehouse.OpenSpec.LaneNew
  alias Lagrange.Loop.{BaseProof, Git, Prompt, Skills, Tasks, Worktree}

  @doc "The reasons to refuse the start, empty when it may go on."
  @spec run(map(), keyword()) :: [String.t()]
  def run(start, opts \\ []) do
    validate = Keyword.get(opts, :validate, &validate/2)
    database = Keyword.get(opts, :database, &database/0)
    base? = Git.commit(start.root, start.base) != nil

    List.flatten([
      Enum.flat_map(start.changes, &error(validate.(start.root, &1))),
      if(base?, do: [], else: ["the base ref #{start.base} is missing"]),
      for(
        tool <- start.config[:tools],
        !System.find_executable(to_string(tool)),
        do: "the tool #{tool} loop: [tools:] names is not on PATH"
      ),
      forbidden(start.env, start.config[:forbidden_env]),
      error(database.()),
      protocol(start.root),
      mutants(start),
      if(base?, do: red_base(start, opts), else: [])
    ])
  end

  defp mutants(start) do
    mutate? =
      Enum.any?(List.wrap((start.config[:finish] || [])[:critical]), &(&1 =~ "gatehouse.mutate"))

    for change <- start.changes,
        !mutate?,
        Tasks.radius(start.root, change) == :critical,
        do:
          "#{change} is critical and finish: [critical:] names no mix gatehouse.mutate command, so its tests are never checked against mutants"
  end

  defp error(:ok), do: []
  defp error({:error, text}), do: [text]

  defp protocol(root) do
    case Skills.find(root, "lagrange-lane-protocol") do
      {:ok, _} ->
        []

      :error ->
        [
          "no skill `lagrange-lane-protocol` under .claude/skills/ or in a plugin the project " <>
            "settings enable; every session follows it"
        ]
    end
  end

  defp validate(root, change) do
    case System.find_executable("openspec") do
      nil ->
        {:error, "openspec is not on PATH, so #{change} cannot be validated"}

      exe ->
        case System.cmd(exe, ["validate", change, "--strict"], cd: root, stderr_to_stdout: true) do
          {_, 0} -> :ok
          {out, _} -> {:error, "#{change} fails openspec validate --strict:\n#{String.trim(out)}"}
        end
    end
  end

  defp database do
    case Lagrange.Loop.Store.Loop |> Ash.Query.limit(1) |> Ash.read() do
      {:ok, _} -> :ok
      {:error, e} -> {:error, "the loop's database is unreachable: #{Exception.message(e)}"}
    end
  rescue
    e -> {:error, "the loop's database is unreachable: #{Exception.message(e)}"}
  catch
    :exit, reason -> {:error, "the loop's database is unreachable: #{inspect(reason)}"}
  end

  @doc "The variables of `env` a `forbidden_env` pattern (`*` matches any run) matches, one reason each."
  @spec forbidden(map(), [String.t()]) :: [String.t()]
  def forbidden(env, patterns) do
    for {name, _value} <- Enum.sort(env),
        pattern <- patterns,
        matches?(name, pattern),
        uniq: true,
        do:
          "the environment holds #{name}, which forbidden_env #{inspect(pattern)} forbids in the coder's environment"
  end

  defp matches?(name, pattern) do
    regex = "^" <> (pattern |> String.split("*") |> Enum.map_join(".*", &Regex.escape/1)) <> "$"
    Regex.match?(Regex.compile!(regex), name)
  end

  defp red_base(start, opts) do
    case proven(start.root, start.base, start.config[:finish_gate]) do
      nil ->
        shared(start, opts)

      by ->
        IO.puts("base #{start.base} already proven by #{by}; finish gate skipped")
        []
    end
  end

  @doc false
  @spec proven(Path.t(), String.t(), String.t() | atom()) :: String.t() | nil
  def proven(root, ref, gate) do
    base = Git.commit(root, ref)

    cond do
      base == nil ->
        nil

      base == Git.commit(root, "refs/remotes/origin/green") ->
        "green"

      Gatehouse.Gates.passed?(gate, base, root) ->
        "the finish gate ledger"

      true ->
        nil
    end
  end

  defp shared(start, opts) do
    sha = Git.commit(start.root, start.base)
    say = Keyword.get(opts, :waiting, &IO.puts/1)

    BaseProof.once(start.proofs, sha,
      mirror: BaseProof.mirror(start.root, start.base),
      poll: opts[:poll],
      proven: fn -> proven(start.root, sha, start.config[:finish_gate]) != nil end,
      prove: fn -> run_finish_gate(start, sha, opts) end,
      waiting: &say.("base #{start.base} is being proved by #{&1}; waiting for its verdict")
    )
  end

  defp record_pass(root, gate, sha) do
    ledger = Gatehouse.Gates.ledger(gate, root)
    tree = Git.run!(root, ["rev-parse", sha <> "^{tree}"])
    File.mkdir_p!(Path.dirname(ledger))
    File.write!(ledger, "#{gate}\t#{sha}\t#{tree}\n", [:append])
  end

  defp run_finish_gate(start, sha, opts) do
    finish = Keyword.fetch!(opts, :finish)
    dir = Path.join(System.tmp_dir!(), "loop-base-#{System.unique_integer([:positive])}")
    Git.run!(start.root, ["worktree", "add", "-q", "--detach", dir, sha])

    try do
      LaneNew.node_modules(start.root, dir)
      prepared = if Keyword.get(opts, :prepare, true), do: Worktree.prepare(dir), else: :ok

      case {prepared, finish.(dir)} do
        {{:error, reason}, _} ->
          [
            "the base #{start.base} could not be prepared for the finish gate: #{inspect(reason, limit: 5)}"
          ]

        {:ok, %{passed: true}} ->
          record_pass(start.root, start.config[:finish_gate], sha)
          []

        {:ok, check} ->
          [
            "the base #{start.base} is red: the finish gate #{start.config[:finish_gate]} fails before any task, so no coder repairs what it did not break\n" <>
              Prompt.findings("Findings", check.findings)
          ]
      end
    after
      Git.run(start.root, ["worktree", "remove", "--force", dir])
    end
  end
end
