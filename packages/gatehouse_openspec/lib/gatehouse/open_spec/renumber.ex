defmodule Gatehouse.OpenSpec.Renumber do
  @moduledoc """
  The hand-back's renumbering (`verification/FR-1031`). On the trial
  merge's tree, an id a lane's change ADDs while the base has since taken
  it, in another change or a spec, moves to the next free id of its
  namespace (`Gatehouse.OpenSpec.IdNext`) in every file of that change and
  in every file the lane changed outside the OpenSpec directory, its tests
  among them, as one commit in the lane's worktree. Only a `draft` change
  is renumbered: an approved or later change's id is a promise, so the
  hand-back fails naming it and both claimants, renumbering nothing. A
  collision no lane change brings is left to `Gatehouse.OpenSpec.Ids`.
  `change/3` moves one draft change's colliding ids on demand
  (`verification/FR-1382`).
  """
  @moduledoc tier: :internal

  alias Gatehouse.OpenSpec
  alias Gatehouse.OpenSpec.{IdNext, Ids, Metadata, Tree}

  @subject "Renumber the lane's draft ids the base took"

  @doc """
  Renumbers the lane at `root` against the trial merge at `merged` of
  `base`: `:ok` when nothing collides, `{:renumbered, text}` after the
  commit, `{:error, text}` when an id is not a draft's to move.
  """
  @spec run(Path.t(), Path.t(), String.t()) ::
          :ok | {:renumbered, String.t()} | {:error, String.t()}
  def run(merged, root, base) do
    tree = Tree.load(merged, OpenSpec.settings(merged))
    lane = lane_changes(root, base, tree.dir)

    case taken(tree, lane) do
      [] ->
        :ok

      taken ->
        with :ok <- drafts_only(tree, taken),
             {:ok, moves} <- moves(taken, &IdNext.next(&1, &2, merged, tree.dir)) do
          rewrite(root, base, tree.dir, moves)
        end
    end
  end

  @doc """
  Moves each id the draft `change` adds that another change or a spec of the
  tree at `root` also holds to an id `IdNext.reserve/4` reserves for the
  branch, in every file of the change and every file the branch added or
  changed since its merge base with `base`. Every id is reserved before any
  file is written; nothing is committed. Answers the moves, `[]` when nothing
  collides.
  """
  @spec change(Path.t(), String.t(), String.t()) ::
          {:ok, [{String.t(), String.t()}]} | {:error, String.t()}
  def change(root, change, base) do
    tree = Tree.load(root, OpenSpec.settings(root))

    with {:ok, status} <- status(tree, change),
         taken when taken != [] <- taken(tree, MapSet.new([change])),
         :ok <- draft(change, status),
         {:ok, moves} <- moves(taken, &IdNext.reserve(&1, &2, root, tree.dir)),
         {:ok, files} <- branch_files(root, base, tree.dir, change) do
      for file <- files, path = Path.join(root, file), File.regular?(path) do
        text = File.read!(path)
        moved = Enum.reduce(moves, text, &replace/2)
        if moved != text, do: File.write!(path, moved)
      end

      {:ok, moves}
    else
      [] -> {:ok, []}
      {:error, _} = error -> error
    end
  end

  defp status(tree, change) do
    case Enum.find(tree.changes, &(&1.id == change)) do
      nil -> {:error, "no open change #{change}"}
      found -> {:ok, Metadata.text(found.metadata, "status")}
    end
  end

  defp draft(_change, "draft"), do: :ok

  defp draft(change, status) do
    {:error,
     "#{change} is #{status || "without a status"}, past draft; its ids are renumbered through " <>
       "a proposed contract (renumber-approved-ids-through-a-proposed-contract), and nothing was written"}
  end

  # The change's own files and the branch's files outside the OpenSpec
  # directory, committed or not, since its merge base with `base`.
  defp branch_files(root, base, dir, change) do
    with {fork, 0} <- git(root, ["merge-base", base, "HEAD"]),
         {diff, 0} <- git(root, ["diff", "--name-only", String.trim(fork)]),
         {new, 0} <- git(root, ["ls-files", "--others", "--exclude-standard"]) do
      own =
        root
        |> Path.join("#{dir}/changes/#{change}/**/*")
        |> Path.wildcard(match_dot: true)
        |> Enum.map(&Path.relative_to(&1, root))

      outside =
        (diff <> new)
        |> String.split("\n", trim: true)
        |> Enum.reject(&String.starts_with?(&1, dir <> "/"))

      {:ok, Enum.uniq(own ++ outside)}
    else
      {out, _} -> {:error, "no merge base with #{base}: #{out}"}
    end
  end

  # The lane's draft claims the base also holds: `{id, lane_change, others}`.
  defp taken(tree, lane) do
    for {id, shape, claimants} <- Ids.collisions(tree),
        shape in [:two_changes, :also_in_spec],
        ours = Enum.filter(claimants, &MapSet.member?(lane, &1)),
        others = claimants -- ours,
        ours != [] and (shape == :also_in_spec or others != []),
        change <- ours,
        do: {id, change, if(shape == :also_in_spec, do: ["#{tree.dir}/specs"], else: others)}
  end

  defp drafts_only(tree, taken) do
    status = Map.new(tree.changes, &{&1.id, Metadata.text(&1.metadata, "status")})

    case Enum.reject(taken, fn {_id, change, _others} -> status[change] == "draft" end) do
      [] ->
        :ok

      kept ->
        lines =
          Enum.map_join(kept, "\n", fn {id, change, others} ->
            "  #{id}: #{change} (status: #{status[change] || "none"}) and #{Enum.join(others, ", ")}"
          end)

        {:error,
         "hand-back: an id the base took belongs to a change past draft, so it is not renumbered " <>
           "and nothing was; give the id up in one of the changes by hand:\n" <> lines}
    end
  end

  defp moves(taken, allocate) do
    taken
    |> Enum.map(&elem(&1, 0))
    |> Enum.uniq()
    |> Enum.sort()
    |> Enum.group_by(&namespace/1)
    |> Enum.reduce_while({:ok, []}, fn {namespace, ids}, {:ok, acc} ->
      case allocate.(namespace, length(ids)) do
        {:ok, free} ->
          {:cont, {:ok, acc ++ Enum.zip(ids, free)}}

        {:error, message} ->
          {:halt, {:error, "no free id for #{namespace}: #{message}"}}
      end
    end)
  end

  defp namespace(id), do: id |> String.split("/FR-") |> hd()

  defp rewrite(root, base, dir, moves) do
    files = lane_files(root, base, dir, moves)

    for file <- files do
      path = Path.join(root, file)
      File.write!(path, Enum.reduce(moves, File.read!(path), &replace/2))
    end

    body = Enum.map_join(moves, "\n", fn {from, to} -> "#{from} is now #{to}" end)

    with {_, 0} <- git(root, ["add", "--" | files]),
         {_, 0} <- git(root, ["commit", "-q", "-m", @subject, "-m", body]) do
      {:renumbered, "hand-back: renumbered the lane's draft ids the base took:\n" <> body}
    else
      {out, _} -> {:error, "hand-back: renumbering could not commit:\n" <> out}
    end
  end

  defp replace({from, to}, text) do
    String.replace(text, ~r/(?<![A-Za-z0-9-])#{Regex.escape(from)}(?![0-9A-Za-z])/, to)
  end

  # Every file of a lane change that claims a moved id, and every file the
  # lane changed outside the OpenSpec directory, that names one.
  defp lane_files(root, base, dir, moves) do
    {:ok, changed} = changed(root, base)
    changes = MapSet.new(changed, &change_of(&1, dir))

    (changed ++ Enum.flat_map(changes, &tracked(root, "#{dir}/changes/#{&1}")))
    |> Enum.uniq()
    |> Enum.filter(fn file ->
      outside? = not String.starts_with?(file, dir <> "/")
      in_change? = change_of(file, dir) != nil
      path = Path.join(root, file)

      (outside? or in_change?) and File.regular?(path) and
        Enum.any?(moves, fn move -> replace(move, File.read!(path)) != File.read!(path) end)
    end)
    |> Enum.sort()
  end

  defp tracked(root, path) do
    {out, 0} = git(root, ["ls-files", "--", path])
    String.split(out, "\n", trim: true)
  end

  defp lane_changes(root, base, dir) do
    case changed(root, base) do
      {:ok, files} ->
        files |> Enum.map(&change_of(&1, dir)) |> Enum.reject(&is_nil/1) |> MapSet.new()

      :error ->
        MapSet.new()
    end
  end

  defp change_of(file, dir) do
    case Path.split(file) do
      [^dir, "changes", change, _ | _] when change != "archive" -> change
      _ -> nil
    end
  end

  # The files the lane changed since it left the base.
  defp changed(root, base) do
    with {fork, 0} <- git(root, ["merge-base", base, "HEAD"]),
         {out, 0} <- git(root, ["diff", "--name-only", String.trim(fork), "HEAD"]) do
      {:ok, String.split(out, "\n", trim: true)}
    else
      _ -> :error
    end
  end

  defp git(root, args), do: System.cmd("git", args, cd: root, stderr_to_stdout: true)
end
