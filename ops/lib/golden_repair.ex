defmodule Ops.GoldenRepair do
  @moduledoc """
  Golden sets re-recorded when only their volatile fields moved
  (`testing/FR-033`). A set's committed `manifest.json` lists `volatile:`
  paths; a fresh recording whose items differ from the committed ones only
  at those paths replaces the set, and any other difference leaves the set
  as it is and is reported by set, item, field and both values. Not
  compiled into any application: `mix fix --golden` and the graders load it
  with `Code.require_file/2`.
  """

  @root Path.expand("../..", __DIR__)
  @sets "apps/axonn/test/fixtures/recordings/golden"
  @version "v1"
  @manifest "manifest.json"

  @type diff :: %{item: String.t(), field: String.t(), from: term(), to: term()}
  @type result :: %{
          required(:set) => String.t(),
          required(:status) => :rerecorded | :current | :changed | :unrecorded,
          optional(:diffs) => [diff()],
          optional(:output) => String.t()
        }

  @doc """
  Records each set under `sets_dir` afresh with `record:` (a function of the
  set's name and an empty output directory; by default the `:record_golden`
  tier's test) and replaces the set when the recording differs only at the
  committed manifest's volatile paths.
  """
  @spec fix(Path.t(), keyword()) :: [result()]
  def fix(sets_dir \\ Path.join(@root, @sets), opts \\ []) do
    record = Keyword.get(opts, :record, &record/2)

    for dir <-
          sets_dir |> Path.join("*/#{@version}/#{@manifest}") |> Path.wildcard() |> Enum.sort() do
      version_dir = Path.dirname(dir)
      set = version_dir |> Path.dirname() |> Path.basename()
      out = Path.join(System.tmp_dir!(), "golden-#{set}-#{System.unique_integer([:positive])}")

      try do
        case record.(set, out) do
          :ok -> repair(set, version_dir, out)
          {:error, output} -> %{set: set, status: :unrecorded, output: output}
        end
      after
        File.rm_rf!(out)
      end
    end
  end

  @doc "The lines `mix fix --golden` prints for `fix/2`'s results."
  @spec report([result()]) :: String.t()
  def report(results) do
    Enum.map_join(results, "", fn
      %{status: :changed, set: set, diffs: diffs} ->
        "golden: #{set} kept; its recording moved a graded field:\n" <>
          Enum.map_join(diffs, "", fn d ->
            "  #{set} #{d.item} #{d.field}: #{inspect(d.from)} -> #{inspect(d.to)}\n"
          end)

      %{status: :unrecorded, set: set, output: output} ->
        "golden: #{set} kept; its recording failed:\n#{output}\n"

      %{status: status, set: set} ->
        "golden: #{set} #{status}\n"
    end)
  end

  defp repair(set, version_dir, out) do
    old = read(version_dir)
    new = read(out)
    volatile = Map.get(old, "volatile", [])

    case diffs(old, new, volatile) do
      [] when old == new ->
        %{set: set, status: :current}

      [] ->
        File.rm_rf!(version_dir)
        File.cp_r!(out, version_dir)
        write(version_dir, Map.put(new, "volatile", volatile))
        %{set: set, status: :rerecorded}

      diffs ->
        %{set: set, status: :changed, diffs: diffs}
    end
  end

  defp diffs(old, new, volatile) do
    olds = Map.new(old["items"] || [], &{key(&1), &1})
    news = Map.new(new["items"] || [], &{key(&1), &1})

    for k <- Enum.uniq(Map.keys(olds) ++ Map.keys(news)),
        a = mask(olds[k], volatile),
        b = mask(news[k], volatile),
        field <- Enum.uniq(Map.keys(a || %{}) ++ Map.keys(b || %{})),
        from = a[field],
        to = b[field],
        from != to,
        do: %{item: label(k), field: field, from: from, to: to}
  end

  defp key(item), do: {item["item"], item["arm"]}
  defp label({item, nil}), do: item
  defp label({item, arm}), do: "#{item} (#{arm})"

  defp mask(nil, _volatile), do: %{}

  defp mask(item, volatile) do
    Enum.reduce(volatile, item, fn path, acc -> masked(acc, String.split(path, ".")) end)
  end

  defp masked(map, [field]) when is_map(map), do: Map.delete(map, field)

  defp masked(map, [field, "*" | rest]) when is_map(map) do
    case map do
      %{^field => list} when is_list(list) -> Map.put(map, field, Enum.map(list, &part(&1, rest)))
      _ -> map
    end
  end

  defp masked(map, [field | rest]) when is_map(map) do
    case map do
      %{^field => inner} -> Map.put(map, field, masked(inner, rest))
      _ -> map
    end
  end

  defp masked(other, _path), do: other

  defp part(entry, ["digest"]) when is_binary(entry),
    do: entry |> String.split(":", parts: 2) |> hd()

  defp part(entry, rest) when is_map(entry), do: masked(entry, rest)
  defp part(entry, _rest), do: entry

  defp read(dir), do: dir |> Path.join(@manifest) |> File.read!() |> Jason.decode!()

  defp write(dir, manifest),
    do: File.write!(Path.join(dir, @manifest), Jason.encode!(manifest, pretty: true))

  defp record(_set, out) do
    {output, status} =
      System.cmd(
        "mix",
        ["test", "test/eval/record_golden_test.exs", "--only", "record_golden"],
        cd: Path.join(@root, "apps/axonn"),
        env: [{"AXONN_RECORD_GOLDEN", "1"}, {"AXONN_GOLDEN_OUT", out}],
        stderr_to_stdout: true
      )

    if status == 0, do: :ok, else: {:error, output}
  end
end
