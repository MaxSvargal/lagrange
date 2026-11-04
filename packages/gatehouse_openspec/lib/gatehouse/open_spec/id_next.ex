defmodule Gatehouse.OpenSpec.IdNext do
  @moduledoc """
  The next free requirement ids for a capability. Taken means declared: the
  numbers on `### Requirement:` heading lines of a tracked `spec.md` under
  the OpenSpec root, archive included, or cited by tracked source
  (`Gatehouse.OpenSpec.CitedIds`, `testing/FR-298`), and allocation is
  monotonic from the highest, so a gap is never reused. Nothing is reserved;
  two authors asking at once get the same answer, and
  `Gatehouse.OpenSpec.Ids` catches that.
  """
  @moduledoc tier: :public

  @heading_id ~r/^\#\#\#\s+Requirement:.*?`(?<ns>[a-z][a-z0-9-]*)\/FR-[0-9]/m

  @doc """
  The next `count` free ids for `capability`, as `{:ok, ["studio/FR-013"]}`, or
  `{:error, message}` when there is no changes directory under `root` or the
  capability names no known namespace.
  """
  @spec next(String.t(), pos_integer(), Path.t(), String.t()) ::
          {:ok, [String.t()]} | {:error, String.t()}
  def next(capability, count, root \\ File.cwd!(), dir \\ "openspec") do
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

        taken = declared(capability, root, dir) ++ cited
        first = if taken == [], do: 1, else: Enum.max(taken) + 1

        {:ok,
         for(
           n <- first..(first + count - 1)//1,
           do: "#{capability}/FR-#{String.pad_leading("#{n}", 3, "0")}"
         )}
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
