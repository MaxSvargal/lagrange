defmodule Gatehouse.Ceilings do
  @moduledoc """
  A ceiling rises only by a person's `mix gatehouse.ceiling.raise` commit
  (`verification/FR-1277`); the same person rule passes a read-only path only
  persons changed (`verification/FR-9121`).

  A ceiling is the integer in a `<NAME>.ceiling` file of the directory
  `ceilings: [dir: ...]` of `.gatehouse.exs` names (`docs/agents/ceilings`).
  A raise is allowed when a commit between where HEAD left the base and HEAD
  changes only the ceiling file, carries `Approved-By: person`, a `Person:`
  whose email the base's `persons:` list holds and who authored the commit,
  and `Ceiling-Raise: NAME OLD NEW`, and the value is at most `NEW`. The
  range decides, not the branch name, so a detached checkout of `main` at
  the pushed head answers as the lane did. Any other raise is a finding, and
  so is a `Ceiling-Raise:` commit that changes another file; a falling
  ceiling needs nothing. As a `Gatehouse.Check` the findings of `raises/1`
  fail the `:ceilings` step for any actor.
  """
  @moduledoc tier: :internal
  @behaviour Gatehouse.Check

  alias Gatehouse.{Base, Config, Person}

  @default_dir "docs/agents/ceilings"

  @typedoc "A commit between the base and HEAD that carries a `Ceiling-Raise:` trailer."
  @type raise_commit :: %{
          sha: String.t(),
          path: String.t(),
          new: integer(),
          files: [String.t()],
          allowed: boolean()
        }

  @doc "The ceiling file of `name` under `root`, relative to it."
  @spec path(Path.t(), String.t()) :: String.t()
  def path(root, name), do: Path.join(dir(root), name <> ".ceiling")

  defp dir(root), do: root |> settings() |> Keyword.get(:dir, @default_dir)

  @doc "Whether `rel` is a ceiling file of `root`."
  @spec ceiling?(Path.t(), String.t()) :: boolean()
  def ceiling?(root, rel), do: Path.dirname(rel) == dir(root) and Path.extname(rel) == ".ceiling"

  @doc """
  One line for each ceiling under `root` above its value where HEAD left the
  base that no person's raise commit allows, and for each `Ceiling-Raise:`
  commit that changes another file. `opts`: `base:` (`Gatehouse.Base.ref/1`).
  """
  @spec raises(Path.t(), keyword()) :: [String.t()]
  def raises(root, opts \\ []) do
    base = Keyword.get_lazy(opts, :base, fn -> Base.ref(root) end)

    case Base.changes(root, base) do
      {:ok, changes} ->
        commits = commits(root, base)

        widened(commits) ++
          for {:modified, rel} <- changes,
              ceiling?(root, rel),
              finding = raised(root, base, rel, commits),
              do: finding

      {:error, _no_base} ->
        []
    end
  end

  @impl Gatehouse.Check
  def findings(root), do: for(line <- raises(root), do: %Gatehouse.Finding{message: line})

  @doc """
  The paths of `rels` whose every change between the base and HEAD is a
  person commit and that the working tree leaves as committed, the shape
  the readonly gate lets through (`verification/FR-9121`). A person commit
  carries `Approved-By: person` and a `Person:` whose email authored it and
  the base's `persons:` lists, the rule a raise commit meets, and it counts
  for a path only under its own rule (`verification/FR-9139`).
  """
  @spec by_person(Path.t(), String.t(), [String.t()]) :: [String.t()]
  def by_person(_root, _base, []), do: []

  def by_person(root, base, rels) do
    commits = person_commits(root, base)

    with true <- commits != %{},
         {:ok, fork} <- Base.fork(root, base) do
      for rel <- rels,
          {:ok, ""} == git(root, ["status", "--porcelain", "--", rel]),
          only_by?(root, "#{fork}..HEAD", rel, commits),
          do: rel
    else
      _ -> []
    end
  end

  @doc """
  The `{sha, rel}` pairs among `pairs`, first-parent commits since the base,
  that `by_person/3`'s rule opens for `rel`; a merge by the commits it brings
  (`verification/FR-12277`).
  """
  @spec person_changes(Path.t(), String.t(), [{String.t(), String.t()}]) ::
          [{String.t(), String.t()}]
  def person_changes(root, base, pairs) do
    case person_commits(root, base) do
      none when none == %{} ->
        []

      commits ->
        Enum.filter(pairs, fn {sha, rel} -> only_by?(root, "#{sha}^..#{sha}", rel, commits) end)
    end
  end

  defp person_commits(root, base) do
    persons = persons(root, base)
    for c <- walk(root, base), person?(c, persons), into: %{}, do: {c.sha, c}
  end

  defp only_by?(root, range, rel, commits) do
    with {:ok, log} <- git(root, ["log", "--format=%H", range, "--", rel]) do
      shas = String.split(log, "\n", trim: true)
      shas != [] and Enum.all?(shas, &opens?(root, Map.get(commits, &1), rel))
    else
      _ -> false
    end
  end

  defp opens?(_root, nil, _rel), do: false

  defp opens?(root, %{trailers: trailers}, rel) do
    case {trailer(trailers, "Approval-Rule"), trailer(trailers, "Ceiling-Raise")} do
      {"instruction", _raise} ->
        globs = String.split(trailer(trailers, "Covers") || "", ",", trim: true)
        Gatehouse.Glob.match?(Enum.map(globs, &String.trim/1), rel)

      {"by-name", _raise} ->
        rel =~ ~r{^openspec/changes/[^/]+/}

      {nil, raise} when is_binary(raise) ->
        rel == path(root, raise |> String.split() |> List.first(""))

      _other ->
        false
    end
  end

  @doc """
  The emails `persons:` of `.gatehouse.exs` lists where HEAD left `base`, so
  a range cannot add its own author; the working tree's when `base` is `nil`
  or holds no `.gatehouse.exs`.
  """
  @spec persons(Path.t(), String.t() | nil) :: [String.t()]
  def persons(root, base \\ nil) do
    held =
      with ref when is_binary(ref) <- base,
           {:ok, text} <- Base.show(root, ref, Path.basename(Config.path(root))) do
        held(text)
      else
        _ -> Config.get(:persons, [], root)
      end

    for person <- List.wrap(held), is_binary(person), do: String.downcase(person)
  end

  defp held(text) do
    case Code.eval_string(text) do
      {config, _binding} when is_list(config) -> Keyword.get(config, :persons, [])
      _other -> []
    end
  rescue
    _ -> []
  end

  @doc "The integer a ceiling file's `text` holds."
  @spec parse(String.t()) :: {:ok, integer()} | :error
  def parse(text) do
    case Integer.parse(String.trim(text)) do
      {value, ""} -> {:ok, value}
      _ -> :error
    end
  end

  @doc """
  Raises the ceiling `name` under `root` to `value` and commits only its file
  with the trailers of `verification/FR-1277`, returning the commit. Refuses
  an `:agent` or `:runner` actor, a person `persons:` does not list, a missing
  file and a value not above the current one, and writes nothing then.
  `opts`: `actor:`, `reason:` and `person:` (`Gatehouse.Person.git/1`).
  """
  @spec raise_ceiling(Path.t(), String.t(), integer(), keyword()) ::
          {:ok, String.t()} | {:error, String.t()}
  def raise_ceiling(root, name, value, opts) do
    rel = path(root, name)
    file = Path.join(root, rel)

    with :ok <- actor(Keyword.fetch!(opts, :actor)),
         person = Keyword.get_lazy(opts, :person, fn -> Person.git(root) end),
         :ok <- listed(root, person),
         {:ok, text} <- read(file, rel),
         {:ok, old} <- value(text, rel),
         :ok <- above(name, old, value) do
      File.write!(file, "#{value}\n")

      message =
        "Raise the #{name} ceiling from #{old} to #{value}\n\n" <>
          "#{Keyword.fetch!(opts, :reason)}\n\n" <>
          "Approved-By: person\nPerson: #{person}\nCeiling-Raise: #{name} #{old} #{value}\n"

      with {:ok, _} <-
             git(root, ["commit", "-q", "-m", message, "--", rel], [
               {"GATEHOUSE_PERSON_TASK", "1"}
             ]) do
        git(root, ["rev-parse", "HEAD"])
      else
        {:error, output} ->
          File.write!(file, text)
          {:error, "git commit failed, #{rel} is left at #{old}: #{output}"}
      end
    end
  end

  defp actor(:person), do: :ok

  defp actor(actor),
    do:
      {:error,
       "the #{inspect(actor)} actor raises no ceiling; a person runs `mix gatehouse.ceiling.raise`"}

  defp listed(root, person) do
    if Person.email(person) in persons(root),
      do: :ok,
      else:
        {:error,
         "#{person} is not in `persons:` of .gatehouse.exs; only a listed person raises a ceiling"}
  end

  defp read(file, rel) do
    case File.read(file) do
      {:ok, text} -> {:ok, text}
      {:error, _} -> {:error, "#{rel} does not exist; a ceiling rises here, it is not created"}
    end
  end

  defp value(text, rel) do
    with :error <- parse(text), do: {:error, "#{rel} holds no integer"}
  end

  defp above(_name, old, value) when value > old, do: :ok

  defp above(name, old, value),
    do: {:error, "#{name} is at #{old}, so #{value} is no raise; a falling ceiling needs no task"}

  defp commits(root, base) do
    persons = persons(root, base)

    for %{trailers: trailers} = c <- walk(root, base),
        [name, old, new] <- [String.split(trailer(trailers, "Ceiling-Raise") || "")],
        {_old, ""} <- [Integer.parse(old)],
        {new, ""} <- [Integer.parse(new)] do
      commit = %{sha: c.sha, path: path(root, name), new: new, files: files(root, c.sha)}

      allowed =
        person?(c, persons) and commit.files == [commit.path] and at_most?(root, commit)

      Map.put(commit, :allowed, allowed)
    end
  end

  # Each commit between where HEAD left the base and HEAD, with its author's email and trailers.
  defp walk(root, base) do
    with {:ok, fork} <- Base.fork(root, base),
         {:ok, log} <-
           git(root, ["log", "--format=%H%x1f%ae%x1f%(trailers:unfold,only)%x1e", "#{fork}..HEAD"]) do
      for record <- String.split(log, "\x1e", trim: true),
          [sha, author, trailers] <- [record |> String.trim() |> String.split("\x1f")],
          do: %{sha: sha, author: String.downcase(author), trailers: trailers}
    else
      _ -> []
    end
  end

  defp person?(%{author: author, trailers: trailers}, persons) do
    trailer(trailers, "Approved-By") == "person" and
      Person.listed_author?(trailer(trailers, "Person"), author, persons)
  end

  defp trailer(trailers, key) do
    trailers
    |> String.split("\n", trim: true)
    |> Enum.find_value(fn line ->
      case String.split(line, ":", parts: 2) do
        [^key, value] -> String.trim(value)
        _ -> nil
      end
    end)
  end

  defp files(root, sha) do
    case git(root, ["diff-tree", "--no-commit-id", "--name-only", "-r", "--root", sha]) do
      {:ok, out} -> String.split(out, "\n", trim: true)
      {:error, _} -> []
    end
  end

  defp at_most?(root, commit) do
    with {:ok, text} <- git(root, ["show", "#{commit.sha}:./#{commit.path}"]),
         {:ok, value} <- parse(text) do
      value <= commit.new
    else
      _ -> false
    end
  end

  defp widened(commits) do
    for %{files: files, path: path} = commit <- commits,
        others = files -- [path],
        others != [],
        do:
          "#{String.slice(commit.sha, 0, 12)} carries `Ceiling-Raise: #{Path.basename(path, ".ceiling")}` " <>
            "and also changes #{Enum.join(others, ", ")}; a raise commit changes only its ceiling file"
  end

  defp raised(root, base, rel, commits) do
    name = Path.basename(rel, ".ceiling")

    with {:ok, was_text} <- Base.show(root, base, rel),
         {:ok, was} <- parse(was_text),
         {:ok, text} <- File.read(Path.join(root, rel)),
         {:ok, now} <- parse(text),
         true <- now > was,
         false <- Enum.any?(commits, &(&1.allowed and &1.path == rel and now <= &1.new)) do
      "#{rel}: rose from #{was} to #{now} with no person's raise commit; a person runs " <>
        "`mix gatehouse.ceiling.raise #{name} #{now} --reason TEXT`, else keep it at #{was}"
    else
      _ -> nil
    end
  end

  defp settings(root), do: List.wrap(Config.get(:ceilings, [], root))

  defp git(root, args, env \\ []) do
    case System.cmd("git", args, cd: root, stderr_to_stdout: true, env: env) do
      {out, 0} -> {:ok, String.trim(out)}
      {out, _} -> {:error, String.trim(out)}
    end
  end
end
