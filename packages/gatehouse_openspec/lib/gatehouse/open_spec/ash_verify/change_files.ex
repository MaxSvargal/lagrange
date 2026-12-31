defmodule Gatehouse.OpenSpec.AshVerify.ChangeFiles do
  @moduledoc """
  The files a grade reads and records for one change: its contract, its
  baseline, its last verdicts and the other changes' contracts
  (`verification/FR-1078`).
  """
  @moduledoc tier: :internal

  alias Gatehouse.OpenSpec.AshVerify.{Creep, Output}

  @doc "The directory of `change`."
  @spec dir(keyword(), String.t()) :: Path.t()
  def dir(settings, change) do
    dir = Path.join(Gatehouse.OpenSpec.Tree.changes_dir(settings[:openspec]), change)
    if File.dir?(dir), do: dir, else: Mix.raise("no such change: #{dir}")
  end

  @doc "The `contract.yaml` under `dir`."
  @spec contract!(Path.t()) :: map()
  def contract!(dir) do
    path = Path.join(dir, "contract.yaml")

    if !File.exists?(path) do
      Mix.raise("""
      no contract.yaml in #{dir}

      A change graded by this task declares what it intends to change. A
      change that touches no Ash resource and states no requirement belongs
      on the `lagrange-minimal` schema and is not graded here.
      """)
    end

    case Gatehouse.OpenSpec.Contract.yaml(File.read!(path)) do
      {:ok, nil} -> %{}
      {:ok, map} when is_map(map) -> map
      {:ok, _} -> Mix.raise("#{path} must be a YAML mapping")
      {:error, reason} -> Mix.raise("#{path} is not valid YAML: #{inspect(reason)}")
    end
  end

  @doc "The `.baseline.json` under `dir`, `nil` when there is none."
  @spec baseline(Path.t()) :: map() | nil
  def baseline(dir) do
    case File.read(Path.join(dir, ".baseline.json")) do
      {:ok, body} -> JSON.decode!(body)
      {:error, _} -> nil
    end
  end

  defp grade_path(settings, change),
    do: Path.join([settings[:root], ".loop/runs", "#{change}.scenarios.json"])

  @doc "The verdict words the last grade of `change` recorded, by scenario id."
  @spec previous_grade(keyword(), String.t()) :: map()
  def previous_grade(settings, change) do
    with {:ok, body} <- File.read(grade_path(settings, change)),
         {:ok, %{} = previous} <- JSON.decode(body) do
      previous
    else
      _ -> %{}
    end
  end

  @doc "Records `verdicts` over `previous`."
  @spec record_grade(keyword(), String.t(), map(), map()) :: :ok
  def record_grade(settings, change, previous, verdicts) do
    path = grade_path(settings, change)
    File.mkdir_p!(Path.dirname(path))

    current = Map.new(verdicts, fn {id, verdict} -> {id, grade_word(verdict)} end)
    File.write!(path, Output.pretty(Map.merge(previous, current)))
  end

  defp grade_word(:passed), do: "passed"
  defp grade_word({word, _reason}), do: Atom.to_string(word)

  @doc "What the contracts of every other change claim, as `Creep.foreign_claims/1` reads them."
  @spec foreign_claims(keyword(), String.t()) :: map()
  def foreign_claims(settings, change) do
    changes = Gatehouse.OpenSpec.Tree.changes_dir(settings[:openspec])

    [Path.join(changes, "*/contract.yaml"), Path.join(changes, "archive/*/contract.yaml")]
    |> Enum.flat_map(&Path.wildcard/1)
    |> Enum.map(&{&1 |> Path.dirname() |> Path.basename(), &1})
    |> Enum.reject(&(elem(&1, 0) == change))
    |> Enum.flat_map(fn {owner, path} ->
      case YamlElixir.read_from_file(path) do
        {:ok, %{} = contract} -> [{owner, contract}]
        _ -> []
      end
    end)
    |> Creep.foreign_claims()
  end

  @doc "Days since the baseline under `dir` was committed, `nil` when it was not."
  @spec baseline_age_days(Path.t()) :: non_neg_integer() | nil
  def baseline_age_days(dir) do
    path = Path.join(dir, ".baseline.json")

    with true <- File.exists?(path),
         {out, 0} <-
           System.cmd("git", ["log", "-1", "--format=%ct", "--", Path.basename(path)],
             cd: dir,
             stderr_to_stdout: true
           ),
         {seconds, _} <- Integer.parse(String.trim(out)) do
      div(System.os_time(:second) - seconds, 86_400)
    else
      _ -> nil
    end
  end
end
