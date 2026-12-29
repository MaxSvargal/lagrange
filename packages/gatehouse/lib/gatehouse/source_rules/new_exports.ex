defmodule Gatehouse.SourceRules.NewExports do
  @moduledoc """
  A public function the diff adds to a package's `lib/` with no caller in
  `lib/` code outside its module (`testing/FR-306`). One that implements a
  callback, is `@doc false`, sits in a `tier: :internal` module or is named
  in the package's usage rules passes. A zero-arity one returning a bare
  module attribute that only tests call gets its own hint. Only lines added
  since `HEAD` are judged, and untracked files whole; a renamed file is
  judged against its `HEAD` path.

  Packages, consumers and `callbacks:` come from the `package_surface:`
  section of `.gatehouse.exs`.
  """

  @behaviour Gatehouse.SourceRules

  alias Gatehouse.Graph.References
  alias Gatehouse.PackageSurface
  alias Gatehouse.PackageSurface.Callers

  @hint "make it `defp`, add `@doc false`, or name it in usage-rules.md"
  @attribute_hint "assert the behaviour the attribute drives"

  @impl true
  def rules, do: [%{name: "new_exports", check: &check/1}]

  defp check(root) do
    packages = PackageSurface.packages(root)

    case added(root, packages) do
      [] -> []
      added -> judge(root, packages, added)
    end
  end

  defp added(root, packages) do
    with {:ok, diff} <-
           git(root, ["diff", "-U0", "--no-color", "--no-renames", "HEAD", "--", "*.ex"]),
         {:ok, new} <- git(root, ["ls-files", "--others", "--exclude-standard", "--", "*.ex"]),
         {:ok, moves} <-
           git(root, ["diff", "-M", "--name-status", "--no-color", "HEAD", "--", "*.ex"]) do
      untracked = for file <- String.split(new, "\n", trim: true), do: {file, :all}

      renamed =
        for line <- String.split(moves, "\n", trim: true),
            ["R" <> _, from, to] <- [String.split(line, "\t")],
            into: %{},
            do: {to, from}

      for {file, lines} <- hunks(diff) ++ untracked,
          package = owner(root, packages, file),
          package != nil,
          File.regular?(Path.join(root, file)),
          {module, line, head, body} <- defs(PackageSurface.parse(Path.join(root, file)), []),
          lines == :all or line in lines,
          {name, min, max} <- [PackageSurface.signature(head)],
          {module, name, max} not in before(root, Map.get(renamed, file, file)),
          do: %{
            package: package,
            file: file,
            line: line,
            mfa: {module, name, max},
            min: min,
            body: body
          }
    else
      {:error, _} -> []
    end
  end

  defp hunks(diff) do
    {files, _file} =
      diff
      |> String.split("\n")
      |> Enum.reduce({%{}, nil}, fn
        "+++ b/" <> file, {acc, _} ->
          {Map.put_new(acc, file, []), file}

        "+++ " <> _, {acc, _} ->
          {acc, nil}

        "@@ " <> rest, {acc, file} when file != nil ->
          {start, count} =
            case Regex.run(~r/\+(\d+)(?:,(\d+))?/, rest, capture: :all_but_first) do
              [start] -> {String.to_integer(start), 1}
              [start, count] -> {String.to_integer(start), String.to_integer(count)}
            end

          lines = Enum.to_list(start..(start + count - 1)//1)
          {Map.update!(acc, file, &(lines ++ &1)), file}

        _line, acc ->
          acc
      end)

    Map.to_list(files)
  end

  defp owner(root, packages, file) do
    path = Path.expand(file, root)

    Enum.find(packages, fn package ->
      String.starts_with?(path, Path.join(Path.expand(package), "lib") <> "/")
    end)
  end

  defp before(root, file) do
    case git(root, ["show", "HEAD:" <> file]) do
      {:ok, text} ->
        case Code.string_to_quoted(text, columns: false) do
          {:ok, ast} ->
            for {module, _line, head, _body} <- defs(ast, []),
                {name, _min, max} <- [PackageSurface.signature(head)],
                do: {module, name, max}

          {:error, _} ->
            []
        end

      {:error, _} ->
        []
    end
  end

  defp defs({:defmodule, _, [{:__aliases__, _, parts}, [do: body]]}, prefix) do
    if Enum.all?(parts, &is_atom/1), do: defs(body, prefix ++ parts), else: []
  end

  defp defs({:def, meta, [head | rest]}, prefix) when prefix != [],
    do: [{Module.concat(prefix), meta[:line], head, rest}]

  defp defs({skip, _, _}, _prefix) when skip in [:quote, :defimpl, :defp, :defmacro], do: []
  defp defs({_, _, args}, prefix) when is_list(args), do: defs(args, prefix)
  defp defs({left, right}, prefix), do: defs([left, right], prefix)
  defp defs(list, prefix) when is_list(list), do: Enum.flat_map(list, &defs(&1, prefix))
  defp defs(_leaf, _prefix), do: []

  defp judge(root, packages, added) do
    settings = PackageSurface.settings(root)
    exports = Map.new(packages, &{&1, MapSet.new(PackageSurface.exports(&1))})
    compiled = compiled(root, packages, settings, added)
    lib = PackageSurface.uses(lib_roots(root, packages, settings))

    test_roots = Enum.flat_map(packages, &[Path.join(&1, "test"), Path.join(&1, "dev")])

    tests =
      if Enum.any?(added, &attribute?/1), do: PackageSurface.uses(test_roots).calls, else: %{}

    for %{package: package, file: file, mfa: {module, name, arity} = mfa, min: min} = def <- added,
        MapSet.member?(exports[package], {module, name, min, arity}),
        References.tiers(Path.join(root, file))[module] != :internal,
        not Callers.callback?(compiled, settings[:callbacks], module, name, arity),
        not lib_caller?(compiled, lib, module, name, min..arity//1),
        not named?(package, module, name) do
      tested? = Enum.any?(min..arity//1, &Map.has_key?(tests, {module, name, &1}))

      message =
        if attribute?(def) and tested?,
          do:
            "`#{inspect(module)}.#{name}/0` returns a bare module attribute only tests call: #{@attribute_hint}",
          else:
            "`#{label(mfa)}` is a new public function no `lib/` code outside its module calls: #{@hint}"

      %{file: file, line: def.line, message: message}
    end
  end

  defp compiled(root, packages, settings, added) do
    consumers =
      for glob <- settings[:consumers],
          mix <- Path.wildcard(Path.join(root, glob <> "/mix.exs")),
          do: Path.dirname(mix)

    (packages ++ consumers)
    |> Enum.uniq()
    |> Enum.flat_map(fn project ->
      case Callers.ebin(project) do
        nil -> []
        ebin -> [{project, ebin}]
      end
    end)
    |> Map.new()
    |> Callers.read(MapSet.new(added, fn %{mfa: {module, name, _}} -> {module, name} end))
  end

  defp lib_roots(root, packages, settings) do
    consumers =
      for glob <- settings[:consumers],
          dir <- Path.wildcard(Path.join([root, glob, "lib"])),
          do: dir

    Enum.uniq(Enum.map(packages, &Path.join(&1, "lib")) ++ consumers)
  end

  defp lib_caller?(compiled, lib, module, name, arities) do
    Enum.any?(arities, fn arity ->
      compiled_caller? =
        compiled.calls
        |> Map.get({module, name, arity}, [])
        |> Enum.any?(&(&1 != module and get_in(compiled.modules, [&1, :where]) == :lib))

      parsed_caller? =
        case Map.fetch(lib.calls, {module, name, arity}) do
          {:ok, caller} -> caller != module
          :error -> false
        end

      compiled_caller? or parsed_caller?
    end)
  end

  defp named?(package, module, name) do
    short = module |> Module.split() |> List.last()
    names = ["#{inspect(module)}.#{name}", "#{short}.#{name}"]

    [
      Path.join(package, "usage-rules.md")
      | Path.wildcard(Path.join(package, "usage-rules/**/*.md"))
    ]
    |> Enum.filter(&File.regular?/1)
    |> Enum.any?(fn path ->
      text = File.read!(path)
      Enum.any?(names, &String.contains?(text, &1))
    end)
  end

  defp attribute?(%{mfa: {_, _, 0}, body: [[do: {:@, _, [{attr, _, context}]}]]})
       when is_atom(attr) and is_atom(context),
       do: true

  defp attribute?(_def), do: false

  defp label({module, name, arity}), do: "#{inspect(module)}.#{name}/#{arity}"

  # Once per run for the same arguments, shared by every rule process
  # (`testing/FR-1055`).
  defp git(root, args) do
    case Gatehouse.SourceCache.once({:git, root, args}, fn _ ->
           System.cmd("git", args, cd: root, stderr_to_stdout: true)
         end) do
      {out, 0} -> {:ok, out}
      {out, _} -> {:error, out}
    end
  end
end
