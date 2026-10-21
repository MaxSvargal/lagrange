defmodule Ops.BoundaryOptOuts do
  @moduledoc """
  The modules that opt out of the boundary checker, counted per app against
  `ops/baselines/boundary_opt_outs.tsv` (`verification/FR-057`). An opt-out
  is a `use Boundary` whose `check:` sets `in: false` or `out: false`.

  Not compiled into any application: readers load this file with
  `Code.require_file/2`.
  """

  @baseline "ops/baselines/boundary_opt_outs.tsv"
  @header """
  # Modules per app whose `use Boundary` sets `check: [in: false` or
  # `out: false` (verification/FR-057). A row only falls. The shell has none.
  """
  @opt_out ~r/\bcheck:\s*\[[^\]]*\b(?:in|out):\s*false/
  @defmodule ~r/^\s*defmodule\s+([\w.]+)\s+do\b/m

  @type opt_out :: {app :: String.t(), module :: String.t(), file :: String.t()}

  @doc "The baseline's path, relative to the repository root."
  def baseline_path, do: @baseline

  @doc "Every opt-out under `apps/*/lib` in the tree at `root`."
  @spec measure(String.t()) :: [opt_out()]
  def measure(root) do
    root
    |> Path.join("apps/*/lib/**/*.ex")
    |> Path.wildcard()
    |> Enum.sort()
    |> Task.async_stream(&scan(Path.relative_to(&1, root), File.read!(&1)), timeout: :infinity)
    |> Enum.flat_map(fn {:ok, opt_outs} -> opt_outs end)
  end

  @doc "Every opt-out under `apps/*/lib` in the commit `ref` of the repository at `root`."
  @spec measure_at(String.t(), String.t()) :: [opt_out()]
  def measure_at(root, ref) do
    case System.cmd("git", ["grep", "-l", "use Boundary", ref, "--", "apps/"],
           cd: root,
           stderr_to_stdout: true
         ) do
      {out, 0} ->
        out
        |> String.split("\n", trim: true)
        |> Enum.map(&String.replace_prefix(&1, ref <> ":", ""))
        |> Enum.filter(&Regex.match?(~r{\Aapps/[^/]+/lib/.+\.ex\z}, &1))
        |> Enum.flat_map(fn path ->
          {text, 0} = System.cmd("git", ["show", "#{ref}:#{path}"], cd: root)
          scan(path, text)
        end)

      _none ->
        []
    end
  end

  @doc "The opt-outs one source file declares, at `path` under `apps/<app>/lib`."
  @spec scan(String.t(), String.t()) :: [opt_out()]
  def scan(path, text) do
    app = path |> Path.split() |> Enum.at(1)

    text
    |> declarations()
    |> Enum.filter(fn {_offset, declaration} -> Regex.match?(@opt_out, declaration) end)
    |> Enum.map(fn {offset, _declaration} -> {app, module_at(text, offset), path} end)
  end

  defp declarations(text) do
    for [{offset, _length}] <- Regex.scan(~r/\buse Boundary\b/, text, return: :index) do
      rest = binary_part(text, offset, byte_size(text) - offset)
      [first | more] = String.split(rest, "\n")
      continued = Enum.take_while(more, &Regex.match?(~r/\A\s{4,}\S/, &1))
      {offset, Enum.join([first | continued], "\n")}
    end
  end

  defp module_at(text, offset) do
    text
    |> binary_part(0, offset)
    |> then(&Regex.scan(@defmodule, &1))
    |> List.last()
    |> case do
      [_, module] -> module
      nil -> "(no module)"
    end
  end

  @doc "Opt-outs per app, every app under `apps/` at `root` included at zero."
  @spec counts(String.t(), [opt_out()]) :: %{String.t() => non_neg_integer()}
  def counts(root, opt_outs) do
    apps =
      root
      |> Path.join("apps/*/mix.exs")
      |> Path.wildcard()
      |> Map.new(&{&1 |> Path.dirname() |> Path.basename(), 0})

    Enum.reduce(opt_outs, apps, fn {app, _module, _file}, acc ->
      Map.update(acc, app, 1, &(&1 + 1))
    end)
  end

  @doc "The baseline's rows, `app => count`."
  @spec read(String.t()) :: %{String.t() => non_neg_integer()}
  def read(text) do
    for line <- String.split(text, "\n"),
        line = String.trim(line),
        line != "" and not String.starts_with?(line, "#"),
        [app, count | _] = String.split(line, "\t"),
        into: %{},
        do: {app, String.to_integer(String.trim(count))}
  end

  @doc "The baseline file for `rows`."
  @spec render(%{String.t() => non_neg_integer()}) :: String.t()
  def render(rows) do
    @header <> Enum.map_join(Enum.sort(rows), "", fn {app, count} -> "#{app}\t#{count}\n" end)
  end

  @doc """
  `baseline` lowered to `counts` wherever the count is lower: no row rises,
  and an app with no row gets none.
  """
  @spec lowered(map(), map()) :: map()
  def lowered(baseline, counts) do
    Map.new(baseline, fn {app, row} -> {app, min(row, Map.get(counts, app, 0))} end)
  end

  @doc """
  `{:ok, report}` when no app counts more opt-outs than its row, else
  `{:error, report}` naming each app over its row, the row, and each of its
  opt-out modules `previous` (the last committed opt-outs) does not hold.
  """
  @spec verdict(map(), [opt_out()], [opt_out()], map()) :: {:ok | :error, String.t()}
  def verdict(baseline, opt_outs, previous, counts) do
    known = MapSet.new(previous, fn {app, module, _file} -> {app, module} end)

    over =
      for {app, count} <- Enum.sort(counts), count > Map.get(baseline, app, 0) do
        fresh =
          for {^app, module, file} <- opt_outs,
              not MapSet.member?(known, {app, module}),
              do: "    #{module}  #{file}\n"

        "  #{@baseline}\t#{app}\t#{Map.get(baseline, app, 0)}: #{count} opt-outs\n" <>
          Enum.join(fresh)
      end

    case over do
      [] ->
        {:ok, "boundary opt-outs: #{length(opt_outs)}, none over #{@baseline}"}

      lines ->
        {:error,
         "boundary opt-outs over their row (verification/FR-057):\n" <>
           Enum.join(lines) <>
           "declare the module's deps and exports instead of `check: [in: false` / `out: false`"}
    end
  end
end
