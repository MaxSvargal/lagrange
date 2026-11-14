defmodule Gatehouse.Readonly do
  @moduledoc """
  The paths an agent does not edit (`verification/FR-1003`). The `readonly:`
  globs of `.gatehouse.exs` name them, both as the working tree and as the
  base hold it, so a diff that empties the setting still meets it. A diff against the base
  (`Gatehouse.Base`) that adds, changes or deletes a matching file is a
  finding naming the path, the glob and the base. An agent's finding blocks;
  anyone else's is reported (`Gatehouse.Actor`). A ceiling file whose every
  change in the range is a person's raise commit passes
  (`Gatehouse.Ceilings.raised_by_person?/3`, `verification/FR-1277`). With
  no `readonly:` the step finds nothing, and on the base it ends `skipped`.
  """
  @moduledoc tier: :internal

  alias Gatehouse.{Actor, Base, Config}

  @doc """
  The `:readonly` step's outcome over `root`. `actor:`, `base:` and `globs:`
  default to the environment, the resolved base and the `readonly:` setting.
  """
  @spec run(Path.t(), keyword()) :: :ok | {:error, String.t()} | {:warned | :skipped, String.t()}
  def run(root \\ Config.root(), opts \\ []) do
    base = Keyword.get_lazy(opts, :base, fn -> Base.ref(root) end)

    case Keyword.get_lazy(opts, :globs, fn -> globs(root, base) end) do
      [] -> :ok
      globs -> check(root, base, List.wrap(globs), opts)
    end
  end

  defp globs(root, base) do
    Enum.uniq(List.wrap(Config.get(:readonly, [], root)) ++ held(root, base))
  end

  defp held(root, base) do
    with {:ok, text} <- Base.show(root, base, Path.basename(Config.path(root))),
         {config, _binding} when is_list(config) <- Code.eval_string(text) do
      List.wrap(Keyword.get(config, :readonly, []))
    else
      _ -> []
    end
  rescue
    _ -> []
  end

  defp check(root, base, globs, opts) do
    with nil <- Base.skip(root, base),
         {:ok, changes} <- Base.changes(root, base) do
      findings =
        for {kind, path} <- changes,
            glob = Enum.find(globs, &Gatehouse.Glob.match?(&1, path)),
            not raised_by_person?(root, base, kind, path),
            do: "#{path}: #{kind} against #{base}, and `readonly:` holds #{inspect(glob)}"

      Actor.outcome("readonly", findings, Keyword.get_lazy(opts, :actor, &Actor.current/0))
    else
      reason when is_binary(reason) -> {:skipped, reason}
      {:error, message} -> {:error, message}
    end
  end

  # A ceiling file a person raised with `mix gatehouse.ceiling.raise`, and
  # nothing else, passes (`verification/FR-1277`).
  defp raised_by_person?(root, base, :modified, path),
    do: Gatehouse.Ceilings.raised_by_person?(root, base, path)

  defp raised_by_person?(_root, _base, _kind, _path), do: false
end
