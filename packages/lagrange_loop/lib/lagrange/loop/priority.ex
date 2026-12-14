defmodule Lagrange.Loop.Priority do
  @moduledoc """
  Sets the order of startable changes (`coding-loop/FR-055`): writes
  `priority: N` in a change's metadata through the dialect, or removes
  it, in one commit that changes nothing else, through the product's
  commit hooks, with the trailer `Priority-Set-By:`. An archived change,
  an agent and the runner are refused; a hook's refusal leaves the base
  and the working tree as they were.

  The commit is made on the base `Gatehouse.Base.ref/1` names, in a
  temporary worktree of its tip, whatever the checkout's `HEAD` is, and
  is on no ref until `publish/1` moves the base onto it
  (`coding-loop/FR-800`, `coding-loop/FR-802`).
  """
  @moduledoc tier: :internal

  alias Gatehouse.OpenSpec.Metadata
  alias Lagrange.Loop.Git

  @type prepared :: %{
          root: Path.t(),
          base: String.t(),
          tip: String.t(),
          commit: String.t()
        }

  @doc """
  Sets the priority of `change` in the checkout `root` to `value`, a
  non-negative integer or `:none`: `prepare/4`, then `publish/1`. Options
  as `prepare/4`. `{:ok, sha}`, `{:ok, :unchanged}` when the base already
  carries the value (`coding-loop/FR-801`), or `{:error, reason}`.
  """
  @spec set(Path.t(), String.t(), non_neg_integer() | :none, keyword()) ::
          {:ok, String.t() | :unchanged} | {:error, String.t()}
  def set(root, change, value, opts \\ []), do: set_all(root, [{change, value}], opts)

  @doc """
  Sets the priority of each `{change, value}` of `pairs` as `set/4` does, in
  one commit (`coding-loop/FR-2254`): `prepare_all/3`, then `publish/1`.
  """
  @spec set_all(Path.t(), [{String.t(), non_neg_integer() | :none}], keyword()) ::
          {:ok, String.t() | :unchanged} | {:error, String.t()}
  def set_all(root, pairs, opts \\ []) do
    case prepare_all(root, pairs, opts) do
      {:ok, :unchanged} -> {:ok, :unchanged}
      {:ok, prepared} -> publish(prepared)
      {:error, _} = error -> error
    end
  end

  @doc """
  Makes the commit of `set/4` on the base's tip, in a temporary worktree
  removed before it returns; the commit is on no ref. `{:ok, :unchanged}`
  when the base's file already carries `value`: no commit, no hook.
  Options: `:by`
  (`:person` or `:orchestrator`), `:actor` (default the one
  `GATEHOUSE_ACTOR` names, read through `Lagrange.Env`), `:base` (default
  `Gatehouse.Base.ref/1`) and `:tip` (the base commit read, default its
  current one).
  """
  @spec prepare(Path.t(), String.t(), non_neg_integer() | :none, keyword()) ::
          {:ok, prepared() | :unchanged} | {:error, String.t()}
  def prepare(root, change, value, opts \\ []),
    do: prepare_all(root, [{change, value}], opts)

  @doc """
  The commit of `set_all/3`: as `prepare/4`, one commit for every pair whose
  file changes, with one `Change:` trailer each. Every change is read before
  anything is written: a change named twice or not open refuses them all.
  """
  @spec prepare_all(Path.t(), [{String.t(), non_neg_integer() | :none}], keyword()) ::
          {:ok, prepared() | :unchanged} | {:error, String.t()}
  def prepare_all(root, pairs, opts \\ []) do
    actor =
      Keyword.get_lazy(opts, :actor, fn ->
        Gatehouse.Actor.parse(Lagrange.Env.get("GATEHOUSE_ACTOR"))
      end)

    by = Keyword.get(opts, :by, :person)
    base = Keyword.get_lazy(opts, :base, fn -> Gatehouse.Base.ref(root) end)

    with :ok <- permitted(actor),
         {:ok, tip} <- tip(root, base, opts[:tip]),
         {:ok, originals} <- read_all(root, tip, pairs) do
      case for {change, value, path, original} <- originals,
               (text = write(original, value)) != original,
               do: {change, value, path, text} do
        [] ->
          {:ok, :unchanged}

        edits ->
          message =
            "#{subject(edits)}\n\n" <>
              Enum.map_join(edits, "", fn {change, _, _, _} -> "Change: #{change}\n" end) <>
              "Priority-Set-By: #{by}"

          files = for {_, _, path, text} <- edits, do: {path, text}

          with {:ok, commit} <- commit_at(root, tip, files, message),
               do: {:ok, %{root: root, base: base, tip: tip, commit: commit}}
      end
    end
  end

  defp read_all(_root, _tip, []), do: {:error, "no change named"}

  defp read_all(root, tip, pairs) do
    changes = Enum.map(pairs, &elem(&1, 0))

    read =
      for {change, value} <- Enum.uniq_by(pairs, &elem(&1, 0)) do
        path = Path.join(["openspec", "changes", change, ".openspec.yaml"])
        {change, value, path, read_at(root, tip, path, change)}
      end

    refusals =
      Enum.map(Enum.uniq(changes -- Enum.uniq(changes)), &"#{&1} is named twice") ++
        for {_, _, _, {:error, reason}} <- read, do: reason

    if refusals == [],
      do: {:ok, for({change, value, path, {:ok, text}} <- read, do: {change, value, path, text})},
      else: {:error, Enum.join(refusals, "\n")}
  end

  @doc """
  Publishes the commit of `prepared` to the base's remote with a lease on
  the tip read, then moves the local base onto it (`coding-loop/FR-802`):
  `{:ok, sha}`, or `{:error, reason}` naming the refusal with the local
  base where it was. A base with no remote is only moved.
  """
  @spec publish(prepared()) :: {:ok, String.t()} | {:error, String.t()}
  def publish(%{root: root, base: base, tip: tip, commit: commit}) do
    {remote, branch, local} = target(root, base)

    with :ok <- push(root, remote, branch, tip, commit),
         :ok <- move(root, local, tip, commit),
         do: {:ok, commit}
  end

  defp push(_root, nil, _branch, _tip, _commit), do: :ok

  defp push(root, remote, branch, tip, commit) do
    ref = "refs/heads/" <> branch

    case Git.run(root, [
           "push",
           "-q",
           "--force-with-lease=#{ref}:#{tip}",
           remote,
           "#{commit}:#{ref}"
         ]) do
      {:ok, _} ->
        :ok

      {:error, {_, out}} ->
        {:error,
         "the push of the priority commit #{String.slice(commit, 0, 12)} to #{remote} #{branch} was refused: " <>
           String.trim(out)}
    end
  end

  defp permitted(actor) when actor in [:agent, :runner],
    do:
      {:error,
       "GATEHOUSE_ACTOR is #{actor}: only a person or the orchestrator's chat sets a priority"}

  defp permitted(_actor), do: :ok

  defp tip(root, base, nil) do
    case Git.commit(root, base) do
      nil -> {:error, "the base #{base} names no commit"}
      sha -> {:ok, sha}
    end
  end

  defp tip(_root, _base, tip), do: {:ok, tip}

  defp read_at(root, tip, path, change) do
    case Git.run(root, ["show", "#{tip}:#{path}"], trim: false) do
      {:ok, text} ->
        {:ok, text}

      {:error, _} ->
        {:error, "no open change named #{change}; an archived change keeps its order"}
    end
  end

  defp commit_at(root, tip, files, message) do
    dir = Path.join(System.tmp_dir!(), "lagrange-priority-#{System.unique_integer([:positive])}")

    case Git.run(root, ["worktree", "add", "-q", "--detach", dir, tip]) do
      {:ok, _} ->
        try do
          for {path, text} <- files, do: File.write!(Path.join(dir, path), text)
          paths = Enum.map(files, &elem(&1, 0))

          case Git.run(dir, ["commit", "-q", "-m", message, "--" | paths]) do
            {:ok, _} -> {:ok, Git.run!(dir, ["rev-parse", "HEAD"])}
            {:error, {_, out}} -> {:error, "the commit was refused: " <> String.trim(out)}
          end
        after
          _ = Git.run(root, ["worktree", "remove", "--force", dir])
          _ = Git.run(root, ["worktree", "prune"])
        end

      {:error, {_, out}} ->
        {:error, "no worktree of the base at #{tip}: " <> String.trim(out)}
    end
  end

  # `{remote, branch, local}` of a base: `origin/main` publishes to
  # `origin`'s `main` and has no local branch; `main` publishes to its
  # upstream's remote, else `origin` when there is one, and moves `main`.
  defp target(root, base) do
    remotes =
      case Git.run(root, ["remote"]) do
        {:ok, out} -> String.split(out, "\n", trim: true)
        {:error, _} -> []
      end

    with [remote, branch] <- String.split(base, "/", parts: 2),
         true <- remote in remotes do
      {remote, branch, nil}
    else
      _ ->
        remote =
          case Git.run(root, ["config", "branch.#{base}.remote"]) do
            {:ok, remote} when remote not in ["", "."] -> remote
            _ -> if "origin" in remotes, do: "origin"
          end

        {remote, base, base}
    end
  end

  defp move(_root, nil, _tip, _commit), do: :ok

  defp move(root, branch, tip, commit) do
    args =
      case Git.run(root, ["symbolic-ref", "-q", "--short", "HEAD"]) do
        {:ok, ^branch} -> ["merge", "--ff-only", "-q", commit]
        _ -> ["update-ref", "refs/heads/" <> branch, commit, tip]
      end

    case Git.run(root, args, env: Git.runner_env()) do
      {:ok, _} ->
        :ok

      {:error, {_, out}} ->
        {:error, "the base #{branch} did not move to #{commit}: " <> String.trim(out)}
    end
  end

  defp subject([_, _ | _] = edits), do: "Set the priority of #{length(edits)} changes"

  defp subject([{change, value, _, _}]) do
    long = "Set the priority of #{change} to #{value}"
    if String.length(long) <= 72, do: long, else: "Set the priority of a change to #{value}"
  end

  defp write(text, :none) do
    text
    |> String.split("\n")
    |> Enum.reject(&String.match?(&1, ~r/^priority:/))
    |> Enum.join("\n")
  end

  defp write(text, n) when is_integer(n) and n >= 0,
    do: Metadata.put(text, "priority", n)

  @doc "Parses a priority argument: a non-negative integer or `none`."
  @spec parse(String.t()) :: {:ok, non_neg_integer() | :none} | :error
  def parse("none"), do: {:ok, :none}

  def parse(text) do
    case Integer.parse(text) do
      {n, ""} when n >= 0 -> {:ok, n}
      _ -> :error
    end
  end
end
