defmodule Gatehouse.OpenSpec.PersonBranches do
  @moduledoc """
  The person items of the base and of every unlanded lane branch, each
  listed once (`verification/FR-1119`). A branch's tree is read from git
  objects: its change folders are extracted to a temporary directory and a
  patch is checked against a temporary index of the tree, so no ref, index
  or worktree file changes. The items of a tree are cached under the common
  git directory by tree hash and code version. Ownership and deadline items
  describe the repository rather than a change and come from the checkout.
  """
  @moduledoc tier: :internal

  alias Gatehouse.OpenSpec.PersonQueue

  @default_branches ["lane/*", "loop/*"]

  @type branch :: %{name: String.t(), tree: String.t(), time: integer()}

  @doc """
  The open items of the base and the unlanded lanes, each with `branches`
  (`base` first) and `note`. `today:` and `within:` pass to
  `PersonQueue.items/2` for the checkout's deadlines.
  """
  @spec items(Path.t(), keyword()) :: [map()]
  def items(root, opts \\ []) do
    settings = Gatehouse.OpenSpec.settings(root)
    base = Gatehouse.Base.ref(root)
    sources = sources(root, base)

    read =
      for {name, branch} <- sources,
          do: {name, branch, tree_items(root, branch.tree, settings)}

    here =
      root
      |> PersonQueue.items(Keyword.merge(opts, scope: :repository, settings: settings))
      |> Enum.map(&Map.merge(&1, %{branches: [checkout_name(root, base)], note: nil}))

    merge(read) ++ here
  end

  @doc "The base as `base` and each unlanded branch matching `lanes: [branches:]`, by name."
  @spec sources(Path.t(), String.t()) :: [{String.t(), branch()}]
  def sources(root, base) do
    case branch(root, base) do
      nil -> []
      tip -> [{"base", tip} | for(lane <- lanes(root, base), do: {lane.name, lane})]
    end
  end

  @doc "The local branches matching the `lanes: [branches:]` globs whose tip `base` does not hold."
  @spec lanes(Path.t(), String.t()) :: [branch()]
  def lanes(root, base) do
    patterns = Keyword.get(Gatehouse.Config.section(:lanes, root), :branches, @default_branches)
    format = "--format=%(refname:short)%09%(objectname)%09%(tree)%09%(committerdate:unix)"

    {:ok, out} = git(root, ["for-each-ref", format | Enum.map(patterns, &"refs/heads/#{&1}")])

    for row <- String.split(out, "\n", trim: true),
        [name, tip, tree, time] = String.split(row, "\t"),
        name != base,
        not match?({:ok, _}, git(root, ["merge-base", "--is-ancestor", tip, base])),
        uniq: true,
        do: %{name: name, tree: tree, time: String.to_integer(time)}
  end

  defp branch(root, ref) do
    with {:ok, tree} <- git(root, ["rev-parse", "--verify", "-q", ref <> "^{tree}"]),
         {:ok, time} <- git(root, ["log", "-1", "--format=%ct", ref]) do
      %{name: ref, tree: tree, time: String.to_integer(time)}
    else
      _ -> nil
    end
  end

  defp checkout_name(root, base) do
    case git(root, ~w(rev-parse --abbrev-ref HEAD)) do
      {:ok, ^base} -> "base"
      {:ok, name} -> name
      _ -> "here"
    end
  end

  # One entry per item id: the trees where it is open, base first, its
  # fields from the base or else from the newest branch holding it, and a
  # note when a lane that has not landed holds the anchor answered.
  defp merge(read) do
    open =
      for {name, branch, %{items: items}} <- read,
          item <- items,
          do: {item.id, name, branch, item}

    open
    |> Enum.group_by(&elem(&1, 0))
    |> Enum.map(fn {_id, held} ->
      names = Enum.map(held, &elem(&1, 1))

      {_, _, _, item} =
        Enum.find(held, &(elem(&1, 1) == "base")) || Enum.max_by(held, &elem(&1, 2).time)

      answered =
        for {name, _branch, %{files: files}} <- read,
            name != "base",
            "base" in names,
            name not in names,
            MapSet.member?(files, anchor_file(item.anchor)),
            do: name

      Map.merge(item, %{
        branches: names,
        note: if(answered != [], do: "answered on #{Enum.join(answered, ", ")}, not landed")
      })
    end)
    |> PersonQueue.sort()
  end

  defp anchor_file(anchor), do: anchor |> String.split("#") |> hd()

  defp tree_items(root, tree, settings) do
    cache = cache_path(root, tree)

    case cache && File.read(cache) do
      {:ok, json} ->
        decode(json)

      _ ->
        result = read_tree(root, tree, settings)

        if cache do
          File.mkdir_p!(Path.dirname(cache))

          File.write!(
            cache,
            JSON.encode!(%{items: result.items, files: MapSet.to_list(result.files)})
          )
        end

        result
    end
  end

  defp read_tree(root, tree, settings) do
    changes = Path.join(settings[:root], "changes")

    dir =
      Path.join(
        System.tmp_dir!(),
        "gatehouse-person-#{tree}-#{System.unique_integer([:positive])}"
      )

    File.mkdir_p!(dir)

    try do
      {:ok, listing} = git(root, ["ls-tree", "-r", "--name-only", tree, "--", changes])

      files =
        listing
        |> String.split("\n", trim: true)
        |> Enum.reject(&String.starts_with?(&1, Path.join(changes, "archive/")))

      extract(root, tree, files, dir)
      index = Path.join(dir, ".gatehouse-index")
      env = [{"GIT_INDEX_FILE", index}]
      {_, 0} = System.cmd("git", ["read-tree", tree], cd: root, env: env, stderr_to_stdout: true)

      applied? = fn path ->
        match?(
          {_, 0},
          System.cmd("git", ~w(apply --cached --reverse --check) ++ [Path.join(dir, path)],
            cd: root,
            env: env,
            stderr_to_stdout: true
          )
        )
      end

      %{
        items: PersonQueue.items(dir, scope: :changes, settings: settings, applied?: applied?),
        files: MapSet.new(files)
      }
    after
      File.rm_rf!(dir)
    end
  end

  defp extract(_root, _tree, [], _dir), do: :ok

  defp extract(root, tree, files, dir) do
    archive = Path.join(dir, ".gatehouse-tree.tar")

    for chunk <- Enum.chunk_every(files, 500) do
      {:ok, _} = git(root, ["archive", "-o", archive, tree, "--" | chunk])
      {_, 0} = System.cmd("tar", ["-x", "-f", archive, "-C", dir], stderr_to_stdout: true)
    end

    File.rm!(archive)
  end

  defp decode(json) do
    %{"items" => items, "files" => files} = JSON.decode!(json)
    %{items: Enum.map(items, &atomize/1), files: MapSet.new(files)}
  end

  defp atomize(item),
    do: Map.new(item, fn {key, value} -> {String.to_existing_atom(key), value} end)

  defp cache_path(root, tree) do
    with {:ok, dir} <- git(root, ~w(rev-parse --git-common-dir)) do
      version =
        [PersonQueue, Gatehouse.OpenSpec.PersonFiles, Gatehouse.OpenSpec.Escalation, __MODULE__]
        |> Enum.map(& &1.module_info(:md5))
        |> :erlang.md5()
        |> Base.encode16(case: :lower)
        |> binary_part(0, 12)

      Path.join([Path.expand(dir, root), "gatehouse", "person", "#{tree}-#{version}.json"])
    else
      _ -> nil
    end
  end

  defp git(root, args) do
    case System.cmd("git", args, cd: root, stderr_to_stdout: true) do
      {out, 0} -> {:ok, String.trim(out)}
      {out, _} -> {:error, out}
    end
  end
end
