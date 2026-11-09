defmodule Ops.ReplayKeys do
  @moduledoc """
  A stage's replay key holds an md5 of the compiled role module (`engine/FR-404`), so a change
  to code that a macro of `packages/lagrange_engine/lib` injects into a product's role moves
  that role's beam and every recorded golden set with it (`engine/FR-605`). A diff against the
  base (`Gatehouse.Base`) that changes a `quote` inside a `defmacro` of a module there is a
  finding naming the file and module, unless the package's CHANGELOG gained a line naming
  replay keys; the finding gives the line to add. An agent's finding blocks, anyone else's is
  reported (`Gatehouse.Actor`).
  """

  alias Gatehouse.{Actor, Base, Config}

  @dir "packages/lagrange_engine"
  @changelog @dir <> "/CHANGELOG.md"

  @doc """
  The step's outcome over `root`. `actor:` and `base:` default to the environment and the
  resolved base.
  """
  @spec run(Path.t(), keyword()) :: :ok | {:error, String.t()} | {:warned | :skipped, String.t()}
  def run(root \\ Config.root(), opts \\ []) do
    base = Keyword.get_lazy(opts, :base, fn -> Base.ref(root) end)

    with nil <- Base.skip(root, base),
         {:ok, changes} <- Base.changes(root, base) do
      moved = moved(root, base, changes)

      findings =
        if moved == [] or noticed?(root, base),
          do: [],
          else: Enum.map(moved, &finding/1)

      Actor.outcome("replay_keys", findings, Keyword.get_lazy(opts, :actor, &Actor.current/0))
    else
      reason when is_binary(reason) -> {:skipped, reason}
      {:error, message} -> {:error, message}
    end
  end

  defp finding({file, module}) do
    "#{file}: the code `use #{module}` injects changed, which moves the replay key of every " <>
      "role that uses it (`engine/FR-404`); add to #{@changelog}: " <>
      ~s("Replay keys move for roles that use `#{module}`; re-record with `mix fix --golden`")
  end

  defp moved(root, base, changes) do
    for {kind, path} <- changes,
        String.starts_with?(path, @dir <> "/lib/"),
        String.ends_with?(path, ".ex"),
        module <- changed_modules(kind, path, root, base),
        do: {path, module}
  end

  defp changed_modules(kind, path, root, base) do
    old = if kind == :added, do: [], else: injected(Base.show(root, base, path))
    new = if kind == :deleted, do: [], else: injected(File.read(Path.join(root, path)))

    ((old -- new) ++ (new -- old))
    |> Enum.map(&elem(&1, 0))
    |> Enum.uniq()
    |> Enum.sort()
  end

  defp injected({:ok, text}) do
    case Code.string_to_quoted(text) do
      {:ok, ast} -> quotes(ast, nil)
      _ -> []
    end
  end

  defp injected(_missing), do: []

  defp quotes({:defmodule, _, [{:__aliases__, _, parts}, [do: body]]}, parent) do
    quotes(body, Enum.join(List.wrap(parent) ++ [Enum.join(parts, ".")], "."))
  end

  defp quotes({:defmacro, _, [head, [do: body]]}, module) when is_binary(module),
    do: for(quote <- quote_bodies(body), do: {module, head_name(head), quote})

  defp quotes({_, _, args}, module) when is_list(args),
    do: Enum.flat_map(args, &quotes(&1, module))

  defp quotes({left, right}, module), do: quotes(left, module) ++ quotes(right, module)
  defp quotes(list, module) when is_list(list), do: Enum.flat_map(list, &quotes(&1, module))
  defp quotes(_leaf, _module), do: []

  defp head_name({:when, _, [head | _]}), do: head_name(head)
  defp head_name({name, _, args}), do: {name, length(List.wrap(args))}

  defp quote_bodies(body) do
    {_, found} =
      Macro.prewalk(body, [], fn
        {:quote, _, args} = node, acc -> {node, [strip(args) | acc]}
        node, acc -> {node, acc}
      end)

    found
  end

  defp strip(ast),
    do:
      Macro.prewalk(ast, fn
        {form, _meta, args} -> {form, [], args}
        node -> node
      end)

  defp noticed?(root, base) do
    case Base.diff(root, base, [@changelog]) do
      {:ok, diff} ->
        diff
        |> String.split("\n")
        |> Enum.any?(&(String.starts_with?(&1, "+") and &1 =~ ~r/replay keys?/i))

      _ ->
        false
    end
  end
end
