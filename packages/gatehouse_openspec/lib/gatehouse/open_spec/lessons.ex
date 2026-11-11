defmodule Gatehouse.OpenSpec.Lessons do
  @moduledoc """
  The guard a change declares for a lesson (`verification/FR-1016`): each
  `lessons:` entry of its `contract.yaml` names a signature the ledger
  holds, a requirement its spec delta holds, and a check that is a gate
  step, a test of its contract rows or a `mix` task the tree defines, never
  a Markdown file. A `guarded` ledger row names a requirement some spec or
  open change holds.
  """
  @moduledoc tier: :public

  @behaviour Gatehouse.Check

  alias Gatehouse.{Finding, Lessons}
  alias Gatehouse.OpenSpec.{Contract, Tree}

  @gates [:precommit, :prepush, :openspec_check]

  @impl true
  def findings(root), do: findings(root, [])

  @doc false
  @spec findings(Path.t(), keyword()) :: [Finding.t()]
  def findings(root, opts) do
    tree = Tree.load(root, Gatehouse.OpenSpec.settings(root))
    ledger = Lessons.read(Lessons.ledger(root))
    signatures = MapSet.new(ledger, & &1.signature)
    steps = Keyword.get_lazy(opts, :steps, fn -> steps(root) end)
    tasks = mix_tasks(root)

    entries =
      for change <- tree.changes,
          {lessons, tests} = contract(root, change.dir),
          {entry, at} <- Enum.with_index(lessons, 1),
          finding <- judge(change, entry, at, signatures, steps, tasks, tests),
          do: finding

    entries ++ unguarded(ledger, tree)
  end

  @doc "The `{signature, requirement}` of each `lessons:` entry of the change in `dir`."
  @spec entries(Path.t(), String.t()) :: [{String.t(), String.t()}]
  def entries(root, dir) do
    for entry <- elem(contract(root, dir), 0),
        is_binary(entry["signature"]) and is_binary(entry["requirement"]),
        do: {entry["signature"], entry["requirement"]}
  end

  defp contract(root, dir) do
    with {:ok, text} <- File.read(Path.join([root, dir, "contract.yaml"])),
         {:ok, contract} <- Contract.parse(text) do
      lessons = List.wrap(contract.keys["lessons"])
      {Enum.filter(lessons, &is_map/1), Enum.map(contract.scenarios, & &1.test)}
    else
      _ -> {[], []}
    end
  end

  defp judge(change, entry, at, signatures, steps, tasks, tests) do
    sig = entry["signature"]
    req = entry["requirement"]
    check = entry["check"]
    name = "#{change.id} lessons entry #{at}"

    [
      unless(MapSet.member?(signatures, sig),
        do: "#{name}: signature `#{sig}` has no row in openspec/lessons.tsv"
      ),
      unless(is_binary(req) and in_delta?(change, req),
        do: "#{name}: requirement `#{req}` is not in the change's spec delta"
      ),
      check_problem(name, check, steps, tasks, tests)
    ]
    |> Enum.reject(&is_nil/1)
    |> Enum.map(
      &%Finding{rule: "lessons", file: Path.join(change.dir, "contract.yaml"), message: &1}
    )
  end

  defp check_problem(name, check, _steps, _tasks, _tests) when not is_binary(check),
    do: "#{name}: no `check:`"

  defp check_problem(name, check, steps, tasks, tests) do
    cond do
      String.ends_with?(check, ".md") ->
        "#{name}: check `#{check}` is a Markdown file; name a lint, a test, a gate step or a generator"

      check in steps or check in tests or String.replace_prefix(check, "mix ", "") in tasks ->
        nil

      true ->
        "#{name}: check `#{check}` is no gate step, test of the change's contract or mix task"
    end
  end

  defp in_delta?(change, req),
    do: Enum.any?(change.deltas, fn {_cap, _path, text} -> holds?(text, req) end)

  defp holds?(text, req), do: String.contains?(text, "### Requirement: `#{req}`")

  defp unguarded(ledger, tree) do
    texts =
      Enum.map(tree.specs, &elem(&1, 2)) ++
        for change <- tree.changes, {_, _, text} <- change.deltas, do: text

    for %{status: "guarded", requirement: req, signature: sig} <- ledger,
        not Enum.any?(texts, &holds?(&1, req)),
        uniq: true do
      %Finding{
        rule: "lessons",
        file: "openspec/lessons.tsv",
        message: "`#{sig}` is guarded by `#{req}`, which no spec or open change holds"
      }
    end
  end

  defp steps(root) do
    config = Gatehouse.Config.read(root)
    for gate <- @gates, step <- Gatehouse.Gates.steps(gate, config), uniq: true, do: step.name
  rescue
    _ -> []
  end

  defp mix_tasks(root) do
    case System.cmd("git", ~w(ls-files -- *lib/mix/tasks/*.ex), cd: root, stderr_to_stdout: true) do
      {out, 0} -> for path <- String.split(out, "\n", trim: true), do: Path.basename(path, ".ex")
      _ -> []
    end
  end
end
