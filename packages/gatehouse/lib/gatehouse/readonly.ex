defmodule Gatehouse.Readonly do
  @moduledoc """
  The paths an agent does not edit (`verification/FR-1003`). The `readonly:`
  globs of `.gatehouse.exs` name them, both as the working tree and as the
  base hold it, so a diff that empties the setting still meets it. A diff against the base
  (`Gatehouse.Base`) that adds, changes or deletes a matching file is a
  finding naming the path, the glob and the base. An agent's finding blocks;
  anyone else's is reported (`Gatehouse.Actor`). A ceiling file whose every
  change in the range is a person's raise commit passes
  (`Gatehouse.Ceilings.raised_by_person?/3`, `verification/FR-1277`), and
  so does a draft's `contract.yaml` (`draft_contract?/3`,
  `verification/FR-1342`), and so does an `append_only:` path changed in
  place (`coding-loop/FR-712`). With no `readonly:` the step finds nothing, and
  on the base it ends `skipped`.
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
            not draft_contract?(root, base, path),
            not appended?(root, kind, path),
            do: "#{path}: #{kind} against #{base}, and `readonly:` holds #{inspect(glob)}"

      Actor.outcome("readonly", findings, Keyword.get_lazy(opts, :actor, &Actor.current/0))
    else
      reason when is_binary(reason) -> {:skipped, reason}
      {:error, message} -> {:error, message}
    end
  end

  # An `append_only:` path changed in place is the `append_only` step's to
  # judge; its command is how an agent writes it (`coding-loop/FR-712`).
  defp appended?(root, :modified, path),
    do: path in List.wrap(Config.get(:append_only, [], root))

  defp appended?(_root, _kind, _path), do: false

  # A ceiling file a person raised with `mix gatehouse.ceiling.raise`, and
  # nothing else, passes (`verification/FR-1277`).
  defp raised_by_person?(root, base, :modified, path),
    do: Gatehouse.Ceilings.raised_by_person?(root, base, path)

  defp raised_by_person?(_root, _base, _kind, _path), do: false

  @contract ~r{\A((?:.*/)?changes/(?!archive/)[^/]+/)contract\.yaml\z}
  @status ~r/^status:[ \t]*["']?([A-Za-z-]+)["']?[ \t]*(?:#.*)?$/m

  @doc """
  Whether `path`, relative to `root`, is the `contract.yaml` of a change
  that is a draft (`verification/FR-1342`): the working tree's
  `.openspec.yaml` beside it reads `status: draft`, and the copy where HEAD
  left `ref` is absent or reads `status: draft` too, so a diff that moves
  an approved change back to `draft` does not open its contract. An
  archived change's contract is never a draft's. The step asks it with
  its base; the agent hooks ask it with `"HEAD"`.
  """
  @spec draft_contract?(Path.t(), String.t(), String.t()) :: boolean()
  def draft_contract?(root, ref, path) do
    case Regex.run(@contract, path) do
      [_, dir] ->
        meta = dir <> ".openspec.yaml"

        with {:ok, text} <- File.read(Path.join(root, meta)), true <- draft?(text) do
          case Base.show(root, ref, meta) do
            {:ok, held} -> draft?(held)
            :error -> true
          end
        else
          _ -> false
        end

      nil ->
        false
    end
  end

  defp draft?(text), do: match?([_, "draft"], Regex.run(@status, text))
end
