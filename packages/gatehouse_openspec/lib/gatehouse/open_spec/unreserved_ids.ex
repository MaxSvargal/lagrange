defmodule Gatehouse.OpenSpec.UnreservedIds do
  @moduledoc """
  A requirement id the branch adds to a change and nobody reserved for it
  (`verification/FR-1160`). The ids come from the branch's own commits (the
  first-parent line, so a merged-in lane is not counted), the uncommitted
  tracked diff and untracked change specs, less the ids the base branch
  declares. Each is looked up in `Gatehouse.OpenSpec.IdReservations` and on
  the shared remote (`Gatehouse.OpenSpec.IdClaims`). The finding names the
  fix, `mix gatehouse.openspec.id_next --claim ID`. A finding blocks only an
  agent (`Gatehouse.Actor`) with a remote that answers; for anyone else, a
  clone with no remote, or a remote that does not answer it is advisory, and
  `openspec.ids.check` still catches a collision at landing.
  """
  @moduledoc tier: :public

  @behaviour Gatehouse.Check

  alias Gatehouse.Finding
  alias Gatehouse.OpenSpec.{IdClaims, IdReservations}

  @id ~r/(?<![a-z0-9-])[a-z][a-z0-9-]*\/FR-[0-9]+/
  @heading ~r/^\+?\#\#\#\s+Requirement:.*$/m

  @impl true
  def findings(root), do: findings(root, [])

  @doc false
  @spec findings(Path.t(), keyword()) :: [Finding.t()]
  def findings(root, opts) do
    actor = Keyword.get_lazy(opts, :actor, &Gatehouse.Actor.current/0)
    ref = Gatehouse.Base.ref(root)

    if Gatehouse.Base.skip(root, ref) do
      []
    else
      dir = Gatehouse.OpenSpec.settings(root)[:root]

      added =
        root
        |> added(ref, dir)
        |> Enum.reject(&(IdReservations.number(&1) in IdReservations.declared_on_base(root, dir)))

      if added == [], do: [], else: check(added, root, dir, actor)
    end
  end

  @impl true
  def blocking?, do: true

  defp check(added, root, dir, actor) do
    branch = IdReservations.branch(root)
    rows = IdReservations.live(root, dir)
    remote = IdClaims.remote(root)
    claimed = if remote, do: IdClaims.list(root, remote), else: {:ok, []}
    advisory = actor != :agent or remote == nil or claimed == :error

    for id <- added,
        finding = finding(id, branch, rows, claimed, remote, root, advisory),
        do: finding
  end

  defp finding(id, branch, rows, claimed, remote, root, advisory) do
    held_here = Enum.find(rows, &(&1.id == id))

    cond do
      held_here && held_here.branch == branch ->
        nil

      held_here ->
        if merged?(root, held_here.branch),
          do: nil,
          else: held(id, held_here.branch, rows, claimed, advisory)

      match?({:ok, ids} when is_list(ids), claimed) and id in elem(claimed, 1) ->
        holder = IdClaims.holder_branch(root, remote, id)

        if holder == branch or merged?(root, holder),
          do: nil,
          else: held(id, holder, rows, claimed, advisory)

      true ->
        %Finding{
          rule: "unreserved ids",
          file: id,
          advisory: advisory,
          message:
            "#{id} is declared and not reserved#{if claimed == :error, do: " (#{remote} did not answer)"}; run: mix gatehouse.openspec.id_next --claim #{id}"
        }
    end
  end

  # A lane this branch was cut from or merged: its ids are its own.
  defp merged?(_root, nil), do: false

  defp merged?(root, holder),
    do:
      match?(
        {_, 0},
        System.cmd("git", ["merge-base", "--is-ancestor", holder, "HEAD"],
          cd: root,
          stderr_to_stdout: true
        )
      )

  defp held(id, holder, rows, claimed, advisory) do
    {capability, _} = IdReservations.number(id)
    taken = for %{id: i} <- rows, {^capability, n} <- [IdReservations.number(i)], do: n

    remote_taken =
      with {:ok, ids} <- claimed,
           do: for(i <- ids, {^capability, n} <- [IdReservations.number(i)], do: n),
           else: (_ -> [])

    next = Enum.max(taken ++ remote_taken ++ [elem(IdReservations.number(id), 1)]) + 1

    %Finding{
      rule: "unreserved ids",
      file: id,
      advisory: advisory,
      message:
        "#{id} is reserved by #{holder || "another clone"}, not this branch; renumber to #{capability}/FR-#{String.pad_leading("#{next}", 3, "0")}, then run: mix gatehouse.openspec.id_next --claim <id>"
    }
  end

  # Ids on `### Requirement:` lines the work adds under the open changes.
  defp added(root, ref, dir) do
    paths = ["#{dir}/changes/*/specs/*", ":(exclude)#{dir}/changes/archive/*"]

    log =
      git(root, [
        "log",
        "--first-parent",
        "--no-merges",
        "-p",
        "--format=",
        "-U0",
        "#{ref}..HEAD",
        "--" | paths
      ])

    tracked = git(root, ["diff", "-U0", "HEAD", "--" | paths])

    untracked = untracked_text(root, paths)

    patch_ids =
      for line <- String.split(log <> "\n" <> tracked, "\n"),
          String.starts_with?(line, "+###"),
          do: line

    text = Enum.join(patch_ids, "\n") <> "\n" <> untracked

    in_tree = tree_ids(root, dir)

    @heading
    |> Regex.scan(text)
    |> Enum.flat_map(fn [heading] ->
      Regex.scan(@id, heading) |> Enum.take(1) |> List.flatten()
    end)
    |> Enum.uniq()
    |> Enum.filter(&MapSet.member?(in_tree, &1))
    |> Enum.sort()
  end

  defp untracked_text(root, paths) do
    root
    |> git(["ls-files", "-o", "--exclude-standard", "--" | paths])
    |> String.split("\n", trim: true)
    |> Enum.map_join("\n", &File.read!(Path.join(root, &1)))
  end

  # The ids the open changes hold now, so an id renumbered away is not reported.
  defp tree_ids(root, dir) do
    out =
      root
      |> Path.join("#{dir}/changes")
      |> Path.join("*/specs/*/spec.md")
      |> Path.wildcard()
      |> Enum.reject(&String.contains?(&1, "/changes/archive/"))
      |> Enum.map_join("\n", &File.read!/1)

    for [heading] <- Regex.scan(~r/^\#\#\#\s+Requirement:.*$/m, out),
        [id] <- Regex.scan(@id, heading) |> Enum.take(1),
        into: MapSet.new(),
        do: id
  end

  defp git(root, args) do
    case System.cmd("git", args, cd: root, stderr_to_stdout: true) do
      {out, 0} -> out
      _ -> ""
    end
  end
end
