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
  clone asking at once get distinct ids; `next/4` only looks.
  """
  @moduledoc tier: :public

  alias Gatehouse.OpenSpec.IdReservations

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
      {:ok, ids(capability, count, taken, IdReservations.live(root, dir))}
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
    # reservation file.
    with {:ok, taken} <- taken(capability, root, dir) do
      IdReservations.reserve(root, dir, &{:ok, ids(capability, count, taken, &1)})
    end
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
