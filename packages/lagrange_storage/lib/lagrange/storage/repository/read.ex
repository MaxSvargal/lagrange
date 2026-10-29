defmodule Lagrange.Storage.Repository.Read do
  @moduledoc """
  What a project's history says: status, a file's history and its origin, the
  tree at a commit, what changed since one, and the ranges a person wrote.

  Called through `Lagrange.Storage.Repository`, whose moduledoc states the rules
  every part keeps.
  """
  @moduledoc tier: :internal

  alias Lagrange.Storage.Author
  alias Lagrange.Storage.Confinement
  alias Lagrange.Storage.Repository
  alias Lagrange.Storage.Repository.Availability

  # One commit's origin, on a line `person_paths/1` can tell from a filename.
  # See that function on why the marker byte is there.

  # Large enough that a file nobody has churned is one page, small enough
  # that `git log` over a month-old path is not run to completion in a
  # LiveView's process on every file open.
  @default_log_limit 50

  @doc """
  The porcelain status entries of `root`'s working tree, empty when it is clean.

  A reader, and the one question a caller asks about a workspace it does not
  own: whether anything has been written into it. The design materializer
  uses it to tell a race from an ordinary failure.
  """
  @spec status(String.t()) ::
          {:ok, [String.t()]}
          | {:error,
             Repository.failure() | Repository.confinement() | {:not_a_directory, String.t()}}
  def status(root) when is_binary(root) do
    with {:ok, expanded} <- Repository.directory(root),
         {:ok, output} <- Repository.git(expanded, ["status", "--porcelain", "-z"]) do
      {:ok, String.split(output, "\0", trim: true)}
    end
  end

  @doc """
  The working-tree changes under `paths`, one `"XY path"` entry each.

  Unlike `status/1`, untracked files are listed one by one rather than folded
  into their directory, because the design proof commits exactly
  the files codegen wrote and a new `priv/resource_snapshots/` would otherwise
  arrive as one directory entry.
  """
  @spec status(String.t(), [String.t()]) ::
          {:ok, [String.t()]}
          | {:error,
             Repository.failure() | Repository.confinement() | {:not_a_directory, String.t()}}
  def status(root, paths) when is_binary(root) and is_list(paths) do
    with {:ok, expanded} <- Repository.directory(root),
         {:ok, output} <-
           Repository.git(expanded, [
             "status",
             "--porcelain",
             "-z",
             "--untracked-files=all",
             "--" | paths
           ]) do
      {:ok, String.split(output, "\0", trim: true)}
    end
  end

  @doc """
  Every file under `path` that a commit whose message contains `subject` added.
  """
  @spec added_by(String.t(), String.t(), String.t()) ::
          {:ok, [String.t()]}
          | {:error,
             Repository.failure() | Repository.confinement() | {:not_a_directory, String.t()}}
  def added_by(root, subject, path)
      when is_binary(root) and is_binary(subject) and is_binary(path) do
    with {:ok, expanded} <- Repository.directory(root),
         {:ok, output} <-
           Repository.git(expanded, [
             "log",
             "--format=",
             "--name-only",
             "--no-renames",
             "--diff-filter=A",
             "--fixed-strings",
             "--grep=" <> subject,
             "--",
             path
           ]) do
      {:ok, String.split(output, "\n", trim: true)}
    end
  end

  @doc """
  The files directly under `path` in the newest commit whose message contains
  `subject`. `{:ok, []}` when no commit carries it or that commit has no `path`.
  """
  @spec files_at(String.t(), String.t(), String.t()) ::
          {:ok, [String.t()]}
          | {:error,
             Repository.failure() | Repository.confinement() | {:not_a_directory, String.t()}}
  def files_at(root, subject, path)
      when is_binary(root) and is_binary(subject) and is_binary(path) do
    with {:ok, expanded} <- Repository.directory(root),
         {:ok, sha} <-
           Repository.git(expanded, [
             "log",
             "-1",
             "--format=%H",
             "--fixed-strings",
             "--grep=" <> subject
           ]) do
      case String.trim(sha) do
        "" ->
          {:ok, []}

        sha ->
          case Repository.git(expanded, ["ls-tree", "--name-only", sha <> ":" <> path]) do
            {:ok, files} ->
              {:ok, files |> String.split("\n", trim: true) |> Enum.map(&Path.join(path, &1))}

            {:error, _no_such_path} ->
              {:ok, []}
          end
      end
    end
  end

  @doc "The commit `HEAD` names, or the failure git gave when asked."
  @spec head(String.t()) ::
          {:ok, String.t()}
          | {:error,
             Repository.failure() | Repository.confinement() | {:not_a_directory, String.t()}}
  def head(root) when is_binary(root) do
    with {:ok, expanded} <- Repository.directory(root),
         {:ok, output} <- Repository.git(expanded, ["rev-parse", "HEAD"]) do
      {:ok, String.trim(output)}
    end
  end

  @doc """
  The tree `HEAD` points at.

  Two commits with the same tree have byte-identical working trees, which is
  what the publish turns on: re-publishing a workspace nobody has
  touched must reuse the artifact rather than record a second one. The commit
  id cannot answer that — an empty commit, a rebase or a re-checkpoint gives a
  new commit for the same content — so the tree is what an artifact is
  identified by and the commit is what it was built from.
  """
  @spec tree(String.t(), String.t()) ::
          {:ok, String.t()}
          | {:error,
             Repository.failure() | Repository.confinement() | {:not_a_directory, String.t()}}
  def tree(root, rev \\ "HEAD") when is_binary(root) and is_binary(rev) do
    with {:ok, expanded} <- Repository.directory(root),
         :ok <- revision(rev),
         {:ok, output} <- Repository.git(expanded, ["rev-parse", rev <> "^{tree}"]) do
      {:ok, String.trim(output)}
    end
  end

  defp revision("HEAD"), do: :ok
  defp revision(rev), do: Repository.commit_id(rev)

  @doc """
  What changed between `sha` and `HEAD`, one `{status, path}` per file.

  The input a publish's tier classifier reads. `sha` is the
  commit the target environment is pinned to; `HEAD` is what is about to be
  published. A `sha` this repository does not hold is
  `{:error, {:commit_not_found, sha}}` rather than a diff against nothing —
  "everything changed" and "I cannot see the old side" are different answers,
  and only the second may be allowed to raise the tier.

  ⚠️ `-z` and not a newline split. Git quotes a path containing a newline or a
  non-ASCII byte in its default output and does not in `-z`, so a split on
  newlines both mis-parses the quoted form and cuts a legal path in half.
  """
  @spec changed_since(String.t(), String.t(), String.t()) ::
          {:ok, [{:added | :modified | :deleted | :renamed, String.t()}]}
          | {:error,
             Repository.unavailable()
             | Repository.failure()
             | Repository.confinement()
             | {:not_a_directory, String.t()}
             | {:not_a_commit_id, String.t()}
             | {:commit_not_found, String.t()}}
  def changed_since(root, sha, to \\ "HEAD") when is_binary(root) and is_binary(sha) do
    with :ok <- Availability.check_available(),
         {:ok, expanded} <- Repository.directory(root),
         :ok <- Repository.commit_id(sha),
         :ok <- revision(to),
         :ok <- Repository.present(expanded, sha),
         {:ok, output} <-
           Repository.git(
             expanded,
             ["diff", "--name-status", "-M", "-z", sha, to],
             Repository.pinned(expanded)
           ) do
      {:ok, output |> String.split("\0", trim: true) |> name_status([])}
    end
  end

  # A rename record is three fields — `R<score>`, the old path, the new path —
  # and every other record is two. Matched on the letter rather than counted,
  # because the count is only knowable from the letter.
  defp name_status([], acc), do: Enum.reverse(acc)

  defp name_status(["R" <> _score, _old, new | rest], acc),
    do: name_status(rest, [{:renamed, new} | acc])

  defp name_status(["C" <> _score, _old, new | rest], acc),
    do: name_status(rest, [{:added, new} | acc])

  defp name_status([status, path | rest], acc),
    do: name_status(rest, [{status_atom(status), path} | acc])

  defp name_status([_dangling], acc), do: Enum.reverse(acc)

  defp status_atom("A"), do: :added
  defp status_atom("D"), do: :deleted
  defp status_atom(_modified_or_typechange), do: :modified

  @doc """
  One page of the commits that touched `path`, newest first, each saying who is
  responsible for it.

  `{:ok, %{entries: entries, more: more?}}`. `path` is relative to `root` and is
  confined before it reaches git. A path with nothing recorded against it is an
  empty page -- an answer, and not the same value as a repository that could not
  be read, which is a `failure()` (`studio/FR-064/S4` turns on those two being
  distinguishable here).

  ## Options

  * `:limit` -- how many entries the page holds. Defaults to
    `#{@default_log_limit}`.
  * `:cursor` -- the id of the last entry of the previous page. The page
    returned begins after it.

  ## ⚠️ The cursor is a commit, and that is the whole point

  `--skip=N` re-walks from `HEAD`, so a commit written between two pages -- and
  one is written on every debounce burst -- shifts every row down and the reader
  sees an entry twice or misses one. `git log <cursor>^ -- <path>` asks a
  question whose answer cannot depend on what happened since, because it names
  where to start instead of how far in.

  A cursor that is the repository's root commit has no `^` to walk from, and its
  page is empty rather than a git failure: it is the last page, and the caller
  asking for one after it is asking a legitimate question.

  ## ⚠️ Attribution is read from the trailer, never from the address

  `Lagrange.Storage.Author` writes `Lagrange-Origin` for exactly this reader. An
  address is a display name a person can set to anything, and the agent
  addresses are derived from a role value a rename is allowed to change; the
  trailer is the field the platform controls and writes. A commit
  written in the container by a builder's own `git commit` carries no trailer at
  all and is `:unknown` -- a true statement about it, where `:person` would be a
  guess and `:platform` would be a lie.

  ## `more` costs one extra row, not a second walk

  The page asks git for one more entry than it will return and reports whether
  it arrived. Counting the history to learn one boolean walks the same commits
  twice.

  ## The fields are separated by bytes a commit subject cannot contain

  `%x1f` between fields and `%x1e` before each record, because a subject may
  hold newlines of its own and a trailing newline is otherwise indistinguishable
  from an empty last field. Both are ASCII separator controls, and git writes
  neither into a subject.
  """
  @spec log(String.t(), String.t(), keyword()) ::
          {:ok, Repository.page()}
          | {:error,
             Repository.unavailable()
             | Repository.failure()
             | Repository.confinement()
             | {:not_a_directory, String.t()}}
  def log(root, path, opts \\ []) when is_binary(root) and is_binary(path) do
    limit = Keyword.get(opts, :limit, @default_log_limit)
    cursor = Keyword.get(opts, :cursor)

    with :ok <- Availability.check_available(),
         {:ok, expanded} <- Repository.directory(root),
         {:ok, _resolved} <- Confinement.check(expanded, path),
         {:ok, start} <- log_start(expanded, cursor) do
      case start do
        :exhausted -> {:ok, %{entries: [], more: false}}
        {:from, revisions} -> page(expanded, path, revisions, limit)
      end
    end
  end

  # `nil` is the first page and walks from `HEAD`. A cursor walks from the
  # commit before it, and a cursor with nothing before it ends the walk.
  defp log_start(_root, nil), do: {:ok, {:from, []}}

  defp log_start(root, cursor) when is_binary(cursor) do
    case Repository.rev_parse(root, cursor <> "^", Repository.pinned(root)) do
      {:ok, parent} -> {:ok, {:from, [parent]}}
      {:error, _no_parent} -> {:ok, :exhausted}
    end
  end

  defp page(root, path, revisions, limit) do
    args =
      ["log", "--format=" <> log_format(), "--max-count=#{limit + 1}"] ++
        revisions ++ ["--", path]

    with {:ok, output} <- Repository.git(root, args, Repository.pinned(root)) do
      found = entries(output)
      {:ok, %{entries: Enum.take(found, limit), more: length(found) > limit}}
    end
  end

  defp log_format do
    trailer = fn key -> "%(trailers:key=#{key},valueonly)" end

    Enum.join(
      [
        "%x1e%H",
        "%s",
        "%an",
        "%ae",
        "%aI",
        trailer.(Author.origin_trailer()),
        trailer.(Author.run_trailer())
      ],
      "%x1f"
    )
  end

  defp entries(output) do
    output
    |> String.split("\x1e", trim: true)
    |> Enum.map(&entry/1)
  end

  defp entry(record) do
    [id, subject, name, email, at, origin, run_id] =
      record |> String.split("\x1f") |> Enum.map(&String.trim/1)

    %{
      id: id,
      subject: subject,
      name: name,
      email: email,
      at: at,
      origin: origin(origin),
      run_id: presence(run_id)
    }
  end

  defp origin("person"), do: :person
  defp origin("agent"), do: :agent
  defp origin("platform"), do: :platform
  defp origin(_absent_or_unrecognised), do: :unknown

  defp presence(""), do: nil
  defp presence(value), do: value

  @doc """
  The line ranges of `path` whose last touch was a person
  (`004-FR-066`).

  `{:ok, [%{first: line, last: line}]}`, ascending, one entry per run of
  consecutive lines, both bounds inclusive and 1-based. A file no person has
  touched is an empty list -- an answer, like an empty page of `log/3`, not the
  same thing as a repository that could not be read.

  ## ⚠️ There is no `user_edited` attribute, and this is why

  The mark shown on an item and the ranges an agent run is told not to touch are
  the SAME fact, and it is already recorded: the commit a person's edit makes
  carries `Lagrange-Origin: person`, written by `Lagrange.Storage.Author.person/2` and
  read back here. A second store -- a column, a file, a set held in a LiveView --
  would be a second place for that fact to be wrong, and the copy that drifts is
  always the one nothing else reads. `contract.yaml` declares `resources: []`,
  so adding one is scope creep and is graded as such.

  ## ⚠️ The origin is the trailer, read per commit, never the address

  `git blame` says which commit each line came from; it does not say who that
  commit was. The origin is read from each distinct commit's trailer, for the
  reason `log/3` gives at length: an address is a display name anyone can set,
  and a builder's own `git commit` inside the container carries no trailer and
  is `:unknown` rather than `:person`. A line not yet committed belongs to
  nobody and is not reported.
  """
  @spec person_ranges(String.t(), String.t()) ::
          {:ok, [Repository.line_range()]}
          | {:error,
             Repository.unavailable()
             | Repository.failure()
             | Repository.confinement()
             | {:not_a_directory, String.t()}}
  def person_ranges(root, path) when is_binary(root) and is_binary(path) do
    with :ok <- Availability.check_available(),
         {:ok, expanded} <- Repository.directory(root),
         {:ok, _resolved} <- Confinement.check(expanded, path),
         {:ok, output} <-
           Repository.git(
             expanded,
             ["blame", "--line-porcelain", "--", path],
             Repository.pinned(expanded)
           ) do
      blamed = blamed(output)
      origins = origins(expanded, blamed |> Enum.map(&elem(&1, 1)) |> Enum.uniq())

      {:ok,
       blamed
       |> Enum.filter(fn {_line, id} -> Map.get(origins, id) == :person end)
       |> Enum.map(&elem(&1, 0))
       |> runs()}
    end
  end

  # `<sha> <line in the original> <line in the file>` opens each line's record.
  # `--line-porcelain` repeats every header for every line, so the opening line
  # is the only one that can match this shape: a header value cannot begin with
  # a forty-hex id followed by two numbers, and content lines are TAB-prefixed.
  defp blamed(output) do
    output
    |> String.split("\n")
    |> Enum.flat_map(fn line ->
      case Regex.run(~r/^([0-9a-f]{40}) \d+ (\d+)/, line) do
        [_matched, id, line_number] -> [{String.to_integer(line_number), id}]
        nil -> []
      end
    end)
  end

  defp origins(root, ids) do
    trailer = "%(trailers:key=#{Author.origin_trailer()},valueonly)"

    Map.new(ids, fn id ->
      case Repository.git(
             root,
             ["show", "-s", "--format=" <> trailer, id],
             Repository.pinned(root)
           ) do
        {:ok, output} -> {id, origin(String.trim(output))}
        {:error, _unreadable} -> {id, :unknown}
      end
    end)
  end

  # Consecutive line numbers folded into inclusive ranges. A person who changed
  # one word owns one line; a person who rewrote a paragraph owns the paragraph,
  # and handing an agent twelve separate line numbers for it says less than
  # handing it the paragraph.
  defp runs(lines) do
    lines
    |> Enum.sort()
    |> Enum.reduce([], fn line, acc ->
      case acc do
        [%{last: last} = open | rest] when line == last + 1 -> [%{open | last: line} | rest]
        _new_run -> [%{first: line, last: line} | acc]
      end
    end)
    |> Enum.reverse()
  end

  @doc """
  Every path a person-origin commit has touched, sorted, without duplicates
  (`004-FR-066`).

  `person_ranges/2` answers about one path, and a caller that has to protect a
  whole workspace does not know which paths to ask about. This is that list, and
  it is the cheap half of the pair: one `git log` over the history rather than a
  blame per tracked file.

  ## ⚠️ It is a superset, and the ranges are what narrows it

  A path here has *at some point* been touched by a person. Whether any line of
  it is still theirs is `person_ranges/2`'s answer, and a path whose every
  person-written line has since been rewritten by an agent comes back here with
  `{:ok, []}` from that call. Filtering here instead would mean blaming each
  path twice.

  ## ⚠️ Deleted paths are still listed

  `--diff-filter` is not passed. A path a person edited and something later
  removed is a path a caller may still want to name -- and a filter that hid it
  would have to be a filter on the *current* tree, which this function does not
  read.
  """
  @spec person_paths(String.t()) ::
          {:ok, [String.t()]}
          | {:error,
             Repository.unavailable()
             | Repository.failure()
             | Repository.confinement()
             | {:not_a_directory, String.t()}}
  def person_paths(root) when is_binary(root) do
    with :ok <- Availability.check_available(),
         {:ok, expanded} <- Repository.directory(root),
         {:ok, output} <-
           Repository.git(
             expanded,
             ["log", "--format=" <> origin_line(), "--name-only"],
             Repository.pinned(expanded)
           ) do
      {:ok, person_paths(output, false, [])}
    end
  end

  # ⚠️ A marker byte, not a bare trailer read: `--name-only` prints paths on
  # their own lines, so only a marker tells the trailer line from a file called
  # `person`. `\x01` is not legal in a path, so nothing collides with it.
  defp person_paths([], _person?, acc), do: acc |> Enum.uniq() |> Enum.sort()

  defp person_paths(output, person?, acc) when is_binary(output),
    do: person_paths(String.split(output, "\n"), person?, acc)

  defp person_paths(["\x01" <> stated | rest], _person?, acc),
    do: person_paths(rest, origin(String.trim(stated)) == :person, acc)

  defp person_paths(["" | rest], person?, acc), do: person_paths(rest, person?, acc)

  defp person_paths([path | rest], true, acc), do: person_paths(rest, true, [path | acc])

  defp person_paths([_path | rest], false, acc), do: person_paths(rest, false, acc)

  @doc """
  The contents of `path` as commit `id` left it.

  `{:error, {:absent_at, id, path}}` when that commit's tree has no such path --
  a file added later, or one that had a different name then. That is an answer
  about the history and not a git failure, so it is named rather than passed on
  as one.

  ## ⚠️ The blob is resolved before it is read

  `rev-parse --verify --quiet <id>:<path>` says whether the entry is there;
  `cat-file blob` then reads the object it named. `git show <id>:<path>` would
  do both in one call, at the cost of telling *absent* from *broken* by matching
  git's English -- which changes between versions and is translated.
  """
  @spec show(String.t(), String.t(), String.t()) ::
          {:ok, binary()}
          | {:error,
             Repository.unavailable()
             | Repository.failure()
             | Repository.confinement()
             | {:not_a_directory, String.t()}
             | {:absent_at, String.t(), String.t()}}
  def show(root, id, path) when is_binary(root) and is_binary(id) and is_binary(path) do
    with :ok <- Availability.check_available(),
         {:ok, expanded} <- Repository.directory(root),
         {:ok, _resolved} <- Confinement.check(expanded, path),
         {:ok, blob} <- blob_at(expanded, id, path) do
      Repository.git(expanded, ["cat-file", "blob", blob], Repository.pinned(expanded))
    end
  end

  defp blob_at(root, id, path) do
    case Repository.git(
           root,
           ["rev-parse", "--verify", "--quiet", id <> ":" <> path],
           Repository.pinned(root)
         ) do
      {:ok, output} -> {:ok, String.trim(output)}
      {:error, _} -> {:error, {:absent_at, id, path}}
    end
  end

  defp origin_line, do: "\x01%(trailers:key=" <> Author.origin_trailer() <> ",valueonly)"
end
