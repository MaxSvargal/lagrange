defmodule Ops.MechanismFreeze do
  @moduledoc """
  No new gate mechanism outside its owner change (`verification/FR-1338`).
  A diff against the base (`Gatehouse.Base`) that adds a field to the
  `Gatehouse.Step` struct, reads a `GATEHOUSE_` or `LAGRANGE_` environment
  variable the base names nowhere in `packages/*/lib` or `ops/lib`, or adds
  a file under `ops/baselines/` is a finding, unless a commit of the range
  carries a `Change:` trailer naming an owner or the diff edits an owner's
  change directory. An agent's finding blocks; anyone else's is reported
  (`Gatehouse.Actor`).
  """

  alias Gatehouse.{Actor, Base, Config}

  @step "packages/gatehouse/lib/gatehouse/step.ex"
  @baselines "ops/baselines/"
  @code [":(glob)packages/*/lib/**", ":(glob)ops/lib/**"]
  @read ~r/System\.(?:get_env|fetch_env!?)\(\s*"((?:GATEHOUSE|LAGRANGE)_[A-Z0-9_]+)"/
  @name ~r/"((?:GATEHOUSE|LAGRANGE)_[A-Z0-9_]+)"/

  @doc """
  The step's outcome over `root`. `owners:` names the owner changes;
  `actor:` and `base:` default to the environment and the resolved base.
  """
  @spec run(Path.t(), keyword()) :: :ok | {:error, String.t()} | {:warned | :skipped, String.t()}
  def run(root \\ Config.root(), opts \\ []) do
    base = Keyword.get_lazy(opts, :base, fn -> Base.ref(root) end)
    owners = Keyword.fetch!(opts, :owners)

    with nil <- Base.skip(root, base),
         {:ok, fork} <- Base.fork(root, base),
         {:ok, changes} <- Base.changes(root, base),
         {:ok, diff} <- Base.diff(root, base, @code) do
      found = fields(root, base) ++ reads(root, fork, diff) ++ baselines(changes)

      findings =
        if found == [] or owned?(root, fork, changes, owners),
          do: [],
          else: Enum.map(found, &(&1 <> "; " <> owner_hint(owners)))

      Actor.outcome(
        "mechanism_freeze",
        findings,
        Keyword.get_lazy(opts, :actor, &Actor.current/0)
      )
    else
      reason when is_binary(reason) -> {:skipped, reason}
      {:error, message} -> {:error, message}
    end
  end

  defp owner_hint(owners),
    do: "name an owner in a `Change:` trailer: " <> Enum.join(owners, ", ")

  defp fields(root, base) do
    old = struct_fields(Base.show(root, base, @step))
    new = struct_fields(File.read(Path.join(root, @step)))

    for field <- new -- old,
        do: "#{@step}: the step struct gains the field `#{field}`"
  end

  defp struct_fields({:ok, text}) do
    case Code.string_to_quoted(text) do
      {:ok, ast} ->
        {_, found} =
          Macro.prewalk(ast, [], fn
            {:defstruct, _, [fields]} = node, acc when is_list(fields) ->
              {node, acc ++ Enum.map(fields, &field_name/1)}

            node, acc ->
              {node, acc}
          end)

        Enum.reject(found, &is_nil/1)

      _ ->
        []
    end
  end

  defp struct_fields(_missing), do: []

  defp field_name({name, _default}) when is_atom(name), do: name
  defp field_name(name) when is_atom(name), do: name
  defp field_name(_other), do: nil

  defp reads(root, fork, diff) do
    known = base_names(root, fork)

    diff
    |> added_lines()
    |> Enum.flat_map(fn {file, line} ->
      for [_, name] <- Regex.scan(@read, line), name not in known, do: {file, name}
    end)
    |> Enum.uniq()
    |> Enum.map(fn {file, name} ->
      "#{file}: reads `#{name}`, an environment variable the base reads nowhere"
    end)
  end

  defp added_lines(diff) do
    diff
    |> String.split("\n")
    |> Enum.reduce({nil, []}, fn
      "+++ b/" <> file, {_file, acc} -> {file, acc}
      "+++ " <> _, {_file, acc} -> {nil, acc}
      "+" <> line, {file, acc} when is_binary(file) -> {file, [{file, line} | acc]}
      _line, state -> state
    end)
    |> elem(1)
    |> Enum.reverse()
  end

  defp base_names(root, fork) do
    case System.cmd(
           "git",
           ["grep", "-h", "-I", "-E", "\"(GATEHOUSE|LAGRANGE)_[A-Z0-9_]+\"", fork, "--" | @code],
           cd: root,
           stderr_to_stdout: true
         ) do
      {out, 0} -> for [_, name] <- Regex.scan(@name, out), uniq: true, do: name
      _none -> []
    end
  end

  defp baselines(changes) do
    for {:added, path} <- changes,
        String.starts_with?(path, @baselines),
        do: "#{path}: a new baseline file"
  end

  defp owned?(root, fork, changes, owners) do
    trailered?(root, fork, owners) or
      Enum.any?(changes, fn {_kind, path} ->
        Enum.any?(owners, &String.starts_with?(path, "openspec/changes/#{&1}/"))
      end)
  end

  defp trailered?(root, fork, owners) do
    case System.cmd(
           "git",
           ["log", "--format=%(trailers:key=Change,valueonly)", fork <> "..HEAD"],
           cd: root,
           stderr_to_stdout: true
         ) do
      {out, 0} -> out |> String.split("\n", trim: true) |> Enum.any?(&(String.trim(&1) in owners))
      _ -> false
    end
  end
end
