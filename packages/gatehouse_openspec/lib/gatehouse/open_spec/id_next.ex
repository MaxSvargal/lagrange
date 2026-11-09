defmodule Gatehouse.OpenSpec.IdNext do
  @moduledoc """
  The next free requirement ids for a capability. Taken means declared: the
  numbers on `### Requirement:` heading lines of a tracked `spec.md` under
  the OpenSpec root, archive included, or cited by tracked source
  (`Gatehouse.OpenSpec.CitedIds`, `testing/FR-298`), and allocation is
  monotonic from the highest, so a gap is never reused. Ids declared on the
  base branch and ids another worktree's lane has reserved
  (`Gatehouse.OpenSpec.IdReservations`, `verification/FR-1105`) are taken
  too: `reserve/4` records what it answers, under a lock, so lanes of one
  clone asking at once get distinct ids, and claims each on the shared remote
  (`Gatehouse.OpenSpec.IdClaims`, `verification/FR-1158`) so other clones skip
  it; `claim/3` does the same for ids written by hand. `next/4` only looks, remote claims included.
  """
  @moduledoc tier: :public

  alias Gatehouse.OpenSpec.{IdClaims, IdReservations}

  @heading_id ~r/^\#\#\#\s+Requirement:.*?`(?<ns>[a-z][a-z0-9-]*)\/FR-[0-9]/m

  @doc """
  The next `count` free ids for `capability`, as `{:ok, ["studio/FR-013"]}`, or
  `{:error, message}` when there is no changes directory under `root` or the
  capability names no known namespace.
  """
  @spec next(String.t(), pos_integer(), Path.t(), String.t()) ::
          {:ok, [String.t()]} | {:error, String.t()}
  def next(capability, count, root \\ File.cwd!(), dir \\ "openspec") do
    with {:ok, taken} <- taken(capability, root, dir) do
      {:ok, ids(capability, count, taken, IdReservations.live(root, dir) ++ listed(root))}
    end
  end

  # Read-only: the ids the remote holds, none when there is no remote or it does not answer.
  defp listed(root) do
    with remote when remote != nil <- IdClaims.remote(root),
         {:ok, ids} <- IdClaims.list(root, remote) do
      for id <- ids, do: %{id: id, branch: nil}
    else
      _ -> []
    end
  end

  @doc """
  As `next/4`, and records the ids for the current branch and worktree of
  `root` in `Gatehouse.OpenSpec.IdReservations`, so no other caller gets
  them until they are declared on the base branch or the branch is gone.
  """
  @spec reserve(String.t(), pos_integer(), Path.t(), String.t()) ::
          {:ok, [String.t()]} | {:error, String.t()}
  def reserve(capability, count, root \\ File.cwd!(), dir \\ "openspec") do
    # The tree is read before the lock, so the lock is held only for the
    # reservation file and the remote claims.
    with {:ok, taken} <- taken(capability, root, dir) do
      remote = IdClaims.remote(root)
      branch = IdReservations.branch(root)

      IdReservations.reserve(root, dir, fn rows ->
        case remote_claims(remote, root, dir) do
          {:ok, claimed} ->
            claim_next(capability, count, taken, rows ++ claimed, [], {remote, root, branch})

          :local ->
            {:ok, ids(capability, count, taken, rows)}
        end
      end)
    end
  end

  @doc """
  Claims the ids given (`CAPABILITY/FR-N`) for the current branch, here and on
  the shared remote (`verification/FR-1158`). An id another branch holds is
  `{:error, message}` naming the holder and the next free id.
  """
  @spec claim([String.t()], Path.t(), String.t()) :: {:ok, [String.t()]} | {:error, String.t()}
  def claim(wanted, root \\ File.cwd!(), dir \\ "openspec") do
    with {:ok, taken} <- taken_for(wanted, root, dir) do
      remote = IdClaims.remote(root)
      branch = IdReservations.branch(root)

      IdReservations.reserve(root, dir, fn rows ->
        claimed = remote_claims(remote, root, dir)
        all = rows ++ remote_rows(claimed)

        Enum.reduce_while(wanted, {:ok, wanted}, fn id, acc ->
          case claim_wanted(id, rows, claimed, {remote, root, branch}) do
            :ok -> {:cont, acc}
            {:held, who} -> {:halt, {:error, held_message(id, who, taken, all)}}
          end
        end)
      end)
    end
  end

  # The claims on the remote as rows, after releasing those the base
  # declares; `:local` when there is no remote or it does not answer.
  defp remote_claims(nil, _root, _dir), do: :local

  defp remote_claims(remote, root, dir) do
    case IdClaims.list(root, remote) do
      {:ok, ids} ->
        on_base = IdReservations.declared_on_base(root, dir)
        {declared, standing} = Enum.split_with(ids, &(IdReservations.number(&1) in on_base))
        Enum.each(declared, &IdClaims.release(root, remote, &1))
        {:ok, for(id <- standing, do: %{id: id, branch: nil})}

      :error ->
        warn_local("#{remote} unreachable")
    end
  end

  defp remote_rows({:ok, claimed}), do: claimed
  defp remote_rows(:local), do: []

  defp warn_local(why) do
    IO.puts(:stderr, "claims not shared: #{why}; the ids are reserved in this clone only")
    :local
  end

  defp claim_next(_capability, count, _taken, _rows, won, _ctx) when length(won) == count,
    do: {:ok, Enum.reverse(won)}

  defp claim_next(capability, count, taken, rows, won, {remote, root, branch} = ctx) do
    [id] = ids(capability, 1, taken, rows)

    case IdClaims.claim(root, remote, id, branch) do
      :ok ->
        claim_next(capability, count, taken, [%{id: id} | rows], [id | won], ctx)

      :taken ->
        claim_next(capability, count, taken, [%{id: id} | rows], won, ctx)

      :error ->
        warn_local("#{remote} unreachable")
        rest = ids(capability, count - length(won), taken, rows)
        {:ok, Enum.reverse(won) ++ rest}
    end
  end

  defp claim_wanted(id, rows, claimed, {remote, root, branch}) do
    case Enum.find(rows, &(&1.id == id)) do
      %{branch: ^branch} -> :ok
      %{branch: other} -> {:held, other}
      nil -> claim_remote(id, claimed, remote, root, branch)
    end
  end

  defp claim_remote(_id, :local, _remote, _root, _branch), do: :ok

  defp claim_remote(id, {:ok, claimed}, remote, root, branch) do
    if Enum.any?(claimed, &(&1.id == id)) do
      holder = IdClaims.holder_branch(root, remote, id)
      if holder == branch, do: :ok, else: {:held, IdClaims.holder(root, remote, id)}
    else
      case IdClaims.claim(root, remote, id, branch) do
        :ok -> :ok
        :taken -> {:held, IdClaims.holder(root, remote, id)}
        :error -> :ok
      end
    end
  end

  defp held_message(id, who, taken, all) do
    capability = id |> IdReservations.number() |> elem(0)
    [next] = ids(capability, 1, Map.fetch!(taken, capability), all)
    "#{id} is held by #{who || "another clone"}; the next free id is #{next}"
  end

  defp taken_for(wanted, root, dir) do
    Enum.reduce_while(wanted, {:ok, %{}}, fn id, {:ok, acc} ->
      with {capability, _n} <- IdReservations.number(id),
           {:ok, taken} <- taken(capability, root, dir) do
        {:cont, {:ok, Map.put(acc, capability, taken)}}
      else
        nil -> {:halt, {:error, "#{id} is not a CAPABILITY/FR-N id"}}
        {:error, _} = error -> {:halt, error}
      end
    end)
  end

  defp ids(capability, count, taken, reservations) do
    reserved =
      for %{id: id} <- reservations, {^capability, n} <- [IdReservations.number(id)], do: n

    first = Enum.max(taken ++ reserved, fn -> 0 end) + 1

    for n <- first..(first + count - 1)//1,
        do: "#{capability}/FR-#{String.pad_leading("#{n}", 3, "0")}"
  end

  defp taken(capability, root, dir) do
    known = known_capabilities(root, dir)

    cond do
      !File.dir?(Path.join([root, dir, "changes"])) ->
        {:error, "no #{dir}/changes here; run it from the project root"}

      capability not in known ->
        {:error, unknown(capability, known, dir)}

      true ->
        cited =
          for %{namespace: ^capability, number: n} <- Gatehouse.OpenSpec.CitedIds.cited(root),
              do: n

        on_base =
          for {^capability, n} <- IdReservations.declared_on_base(root, dir), do: n

        {:ok, declared(capability, root, dir) ++ cited ++ on_base}
    end
  end

  defp unknown(capability, known, dir) do
    """
    no capability `#{capability}`.

    Known: #{Enum.join(known, ", ")}

    A capability gets a namespace by having a spec under `#{dir}/specs/`, or
    by a change proposing one under `#{dir}/changes/*/specs/`. A namespace
    also exists while any requirement heading carries it as a prefix.
    """
  end

  defp known_capabilities(root, dir) do
    specs = Path.wildcard(Path.join([root, dir, "specs/*/spec.md"]))
    deltas = Path.wildcard(Path.join([root, dir, "changes/*/specs/*/spec.md"]))

    (Enum.map(specs, &(&1 |> Path.dirname() |> Path.basename())) ++
       Enum.map(deltas, &(&1 |> Path.dirname() |> Path.basename())) ++
       Enum.flat_map(specs ++ deltas, &heading_namespaces/1))
    |> Enum.uniq()
    |> Enum.sort()
  end

  defp heading_namespaces(file) do
    @heading_id
    |> Regex.scan(File.read!(file), capture: ["ns"])
    |> List.flatten()
  end

  defp declared(capability, root, dir) do
    args = ["grep", "-h", "-E", "^###[[:space:]]+Requirement:", "--", "#{dir}/*spec.md"]
    id = ~r/(?<![a-z0-9-])#{Regex.escape(capability)}\/FR-(?<n>[0-9]+)/

    case System.cmd("git", args, cd: root) do
      {out, 0} ->
        id
        |> Regex.scan(out, capture: ["n"])
        |> Enum.map(fn [n] -> String.to_integer(n) end)

      {_out, 1} ->
        []

      {out, code} ->
        raise "git grep exited #{code}\n#{out}"
    end
  end
end
