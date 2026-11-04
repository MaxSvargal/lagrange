defmodule Gatehouse.OpenSpec.GraderRefs do
  @moduledoc """
  Graders' `source_of(Module)` references to a module no file defines, and
  their repair through git's recorded renames (`testing/FR-032`). The
  graders are the files the `graders:` globs match.
  """
  @moduledoc tier: :public

  @behaviour Gatehouse.Check

  alias Gatehouse.Finding

  @ref ~r/source_of\(([A-Z][\w.]*)\)/
  @defmodule ~r/^\s*defmodule\s+([A-Z][\w.]*)\s+do/m

  @type ref :: %{file: String.t(), line: pos_integer(), module: String.t()}
  @type result :: %{rewritten: [map()], unresolved: [ref()]}

  @impl true
  def findings(root) do
    for ref <- stale(root),
        do: %Finding{
          rule: "grader refs",
          file: ref.file,
          line: ref.line,
          message: "names #{ref.module}, which no file defines; the fix follows a rename"
        }
  end

  @doc "Each reference under `root` to a module no tracked file defines."
  @spec stale(Path.t()) :: [ref()]
  def stale(root) do
    known = known(root)
    for ref <- refs(root), not MapSet.member?(known, ref.module), do: ref
  end

  @doc """
  Rewrites each reference under `root` to a module no file defines to the
  module its file was renamed to, and returns those it rewrote and those it
  could not resolve, which stay as they are.
  """
  @spec fix(Path.t()) :: result()
  def fix(root) do
    known = known(root)
    stale = for ref <- refs(root), not MapSet.member?(known, ref.module), do: ref

    resolved =
      if stale == [],
        do: %{},
        else: stale |> Enum.map(& &1.module) |> Enum.uniq() |> resolve(root, known)

    {fixable, unresolved} = Enum.split_with(stale, &Map.has_key?(resolved, &1.module))

    rewritten =
      for {file, refs} <- Enum.group_by(fixable, & &1.file) do
        path = Path.join(root, file)

        text =
          Enum.reduce(refs, File.read!(path), fn ref, text ->
            String.replace(text, "source_of(#{ref.module})", "source_of(#{resolved[ref.module]})")
          end)

        File.write!(path, text)
        refs
      end
      |> List.flatten()
      |> Enum.map(&Map.put(&1, :from, &1.module))
      |> Enum.map(&Map.put(&1, :to, resolved[&1.module]))

    %{rewritten: rewritten, unresolved: unresolved}
  end

  @doc "The lines `mix fix` prints for a `fix/1` result."
  @spec report(result()) :: String.t()
  def report(%{rewritten: rewritten, unresolved: unresolved}) do
    Enum.map_join(rewritten, "", &"grader-ref: #{&1.file}:#{&1.line} #{&1.from} -> #{&1.to}\n") <>
      Enum.map_join(
        unresolved,
        "",
        &"grader-ref: #{&1.file}:#{&1.line} names #{&1.module}, which no file defines and no rename reaches\n"
      )
  end

  @doc "Each `source_of/1` reference in the graders under `root`."
  @spec refs(Path.t()) :: [ref()]
  def refs(root) do
    for pattern <- Gatehouse.OpenSpec.settings(root)[:graders],
        path <- root |> Path.join(pattern) |> Path.wildcard() |> Enum.sort(),
        source = File.read!(path),
        not String.contains?(source, "# grader-ref: layout"),
        {line, n} <- source |> String.split("\n") |> Enum.with_index(1),
        [_, module] <- Regex.scan(@ref, line),
        do: %{file: Path.relative_to(path, root), line: n, module: module}
  end

  defp known(root) do
    {out, 0} = System.cmd("git", ["ls-files", "--", "*.ex", "*.exs"], cd: root)

    for file <- String.split(out, "\n", trim: true),
        path = Path.join(root, file),
        File.regular?(path),
        [_, module] <- Regex.scan(@defmodule, File.read!(path)),
        into: MapSet.new(),
        do: module
  end

  defp resolve(modules, root, known) do
    {out, 0} =
      System.cmd("git", ~w(log --diff-filter=R --name-status -M50% --format=commit:%H), cd: root)

    renames =
      out
      |> String.split("\n", trim: true)
      |> Enum.reduce({nil, []}, fn
        "commit:" <> hash, {_, acc} ->
          {hash, acc}

        line, {hash, acc} ->
          case String.split(line, "\t") do
            ["R" <> _, from, to] -> {hash, [{hash, from, to} | acc]}
            _ -> {hash, acc}
          end
      end)
      |> elem(1)

    for module <- modules,
        to = renamed(module, renames, root, known),
        into: %{},
        do: {module, to}
  end

  defp renamed(module, renames, root, known) do
    Enum.find_value(renames, fn {hash, from, to} ->
      with {before, 0} <-
             System.cmd("git", ["show", "#{hash}^:#{from}"], cd: root, stderr_to_stdout: true),
           true <- Regex.match?(~r/^\s*defmodule\s+#{Regex.escape(module)}\s+do/m, before),
           path = Path.join(root, to),
           true <- File.regular?(path),
           [_, new] <- Regex.run(@defmodule, File.read!(path)),
           true <- MapSet.member?(known, new) do
        new
      else
        _ -> nil
      end
    end)
  end
end
