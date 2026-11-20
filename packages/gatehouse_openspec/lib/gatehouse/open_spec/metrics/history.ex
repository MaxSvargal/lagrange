defmodule Gatehouse.OpenSpec.Metrics.History do
  @moduledoc """
  Reads, for `Gatehouse.OpenSpec.Metrics`, the first-parent history of the
  base, oldest first: per commit its time, parents, subject, the lane a
  merge names, the author time of that lane's first commit, the commit a
  revert names, the tasks it ticks and the task lines it rewrites, the SCR
  files it adds, the changes it approves and whether its `loop-review` note holds a person's accept; and
  per change its blast radius and task classes.
  """
  @moduledoc tier: :internal

  alias Gatehouse.OpenSpec.{Metadata, Metrics, Tasks}

  @change ~r"^openspec/changes/(?:archive/(?:\d{4}-\d{2}-\d{2}-)?)?([^/]+)/"
  @merge ~r/^Merge (?:branch )?'?([^':\s]+)'?/
  @reverts ~r/This reverts commit ([0-9a-f]{7,40})/
  @accept ~r/^\s*accept\b.*\bperson\b/im

  @doc """
  The commits of `base` at `root`. `since:` limits the lane first-commit
  lookups to merges at or after it.
  """
  @spec read(Path.t(), String.t(), keyword()) :: {:ok, [Metrics.commit()]} | {:error, String.t()}
  def read(root, base, opts \\ []) do
    with {:ok, log, patch, added} <- logs(root, base) do
      known = %{
        root: root,
        since: opts[:since],
        diffs: patch |> records() |> Map.new(fn {sha, body} -> {sha, diff(body)} end),
        scr: added |> records() |> Map.new(fn {sha, body} -> {sha, scr(body)} end),
        accepted: accepted(root)
      }

      commits =
        for record <- String.split(log, "\x1e", trim: true),
            [head | _] = String.split(record, "\x1d"),
            [sha, parents, at, subject, body] <- [String.split(head, "\x1f")],
            do: commit(known, sha, String.split(parents, " ", trim: true), at, subject, body)

      {:ok, commits}
    end
  end

  defp logs(root, base) do
    walk = ["log", "--first-parent", "--diff-merges=first-parent", "-M", "--reverse"]
    format = "--format=%x1e%H%x1f%P%x1f%cI%x1f%s%x1f%b%x1d"
    specs = Enum.map(["tasks.md", ".openspec.yaml"], &(":(glob)openspec/changes/**/" <> &1))

    added = [
      "--name-status",
      "--diff-filter=A",
      "--format=%x1e%H",
      base,
      "--",
      "openspec/changes"
    ]

    with {:ok, log} <- git(root, walk ++ [format, base]),
         {:ok, patch} <- git(root, walk ++ ["-p", "-U0", "--format=%x1e%H", base, "--"] ++ specs),
         {:ok, added} <- git(root, walk ++ added),
         do: {:ok, log, patch, added}
  end

  defp commit(known, sha, parents, at, subject, body) do
    {:ok, at, _} = DateTime.from_iso8601(at)
    {ticks, rewrites, approved} = Map.get(known.diffs, sha, {[], [], []})

    %{
      sha: sha,
      at: at,
      parents: parents,
      subject: subject,
      lane: lane(subject, parents),
      first_at: first_at(known.root, parents, at, known.since),
      reverts: reverts(subject, body),
      ticks: ticks,
      rewrites: rewrites,
      scr: Map.get(known.scr, sha, []),
      approved: approved,
      accepted: MapSet.member?(known.accepted, sha)
    }
  end

  @doc "Per change, active or archived: `blast_radius` and the `classes` of its tasks."
  @spec changes(Path.t()) :: %{String.t() => map()}
  def changes(root) do
    # Erlang's wildcard takes no `/` inside braces.
    dirs =
      Enum.flat_map(["*", "archive/*"], fn dir ->
        Path.wildcard(Path.join([root, "openspec/changes", dir, ".openspec.yaml"]))
      end)

    for meta <- dirs,
        dir = Path.dirname(meta),
        [_, name] <- [change(rel(root, dir) <> "/")],
        into: %{} do
      radius =
        case Metadata.parse(File.read!(meta)) do
          {:ok, map} -> Metadata.text(map, "blast_radius")
          _ -> nil
        end

      tasks = Tasks.parse(read(Path.join(dir, "tasks.md")))

      classes =
        for %{id: id, markers: %{"class" => class}} <- tasks, id, into: %{}, do: {id, class}

      {name, %{blast_radius: radius, classes: classes}}
    end
  end

  defp rel(root, path), do: Path.relative_to(path, Path.expand(root))
  defp change(path), do: Regex.run(@change, path)

  defp read(path) do
    case File.read(path) do
      {:ok, text} -> text
      _ -> nil
    end
  end

  defp records(text) do
    for record <- String.split(text, "\x1e", trim: true),
        [sha | lines] = String.split(record, "\n"),
        do: {String.trim(sha), lines}
  end

  # Ticks: a task line `[ ]` or `[~]` removed and the same id added `[x]`.
  # Rewrites: a task line removed and the same id added with other text.
  # Approvals: a `status: approved` line added to `.openspec.yaml`.
  defp diff(lines) do
    files =
      lines
      |> Enum.chunk_while(nil, &file_chunk/2, &{:cont, &1, nil})
      |> Enum.reject(&is_nil/1)

    ticks =
      for {path, body} <- files,
          String.ends_with?(path, "/tasks.md"),
          [_, c] <- [change(path)],
          id <- ticked(body),
          do: {c, id}

    rewrites =
      for {path, body} <- files,
          String.ends_with?(path, "/tasks.md"),
          [_, c] <- [change(path)],
          id <- rewritten(body),
          do: {c, id}

    approved =
      for {path, body} <- files,
          String.ends_with?(path, "/.openspec.yaml"),
          [_, c] <- [change(path)],
          Enum.any?(body, &String.match?(&1, ~r/^\+status:\s*approved\s*$/)),
          do: c

    {ticks, rewrites, approved}
  end

  defp file_chunk("+++ b/" <> path, acc), do: emit(acc, {path, []})
  defp file_chunk(line, {path, body}), do: {:cont, {path, [line | body]}}
  defp file_chunk(_line, nil), do: {:cont, nil}

  defp emit(nil, next), do: {:cont, next}
  defp emit(acc, next), do: {:cont, acc, next}

  defp ticked(body) do
    {open, done} =
      Enum.reduce(body, {MapSet.new(), []}, fn
        "-" <> line, {open, done} ->
          case Tasks.line(line) do
            %{box: box, id: id} when box in [:open, :in_progress] and id != nil ->
              {MapSet.put(open, id), done}

            _ ->
              {open, done}
          end

        "+" <> line, {open, done} ->
          case Tasks.line(line) do
            %{box: :ticked, id: id} when id != nil -> {open, [id | done]}
            _ -> {open, done}
          end

        _, acc ->
          acc
      end)

    done |> Enum.reverse() |> Enum.filter(&MapSet.member?(open, &1))
  end

  defp rewritten(body) do
    texts = fn sign ->
      for ^sign <> line <- body,
          %{id: id, text: text} when id != nil <- [Tasks.line(line)],
          into: %{},
          do: {id, text}
    end

    {removed, added} = {texts.("-"), texts.("+")}
    for {id, text} <- added, removed[id] not in [nil, text], do: id
  end

  defp scr(lines) do
    for "A\t" <> path <- lines,
        String.contains?(path, "/scr/"),
        [_, c] <- [change(path)],
        do: {c, path}
  end

  defp lane(subject, [_, _ | _]) do
    case Regex.run(@merge, subject) do
      [_, lane] -> lane
      nil -> nil
    end
  end

  defp lane(_subject, _parents), do: nil

  defp first_at(root, [first, side | _], at, since) do
    if since == nil or DateTime.compare(at, since) != :lt do
      with {:ok, out} <- git(root, ["log", "--format=%aI", "#{first}..#{side}"]),
           [_ | _] = times <- String.split(out, "\n", trim: true) do
        times
        |> Enum.map(&(DateTime.from_iso8601(&1) |> elem(1)))
        |> Enum.min(DateTime)
      else
        _ -> nil
      end
    end
  end

  defp first_at(_root, _parents, _at, _since), do: nil

  defp reverts("Revert " <> _, body) do
    case Regex.run(@reverts, body) do
      [_, sha] -> sha
      nil -> nil
    end
  end

  defp reverts(_subject, _body), do: nil

  # The commits whose `loop-review` note holds a person's accept
  # (`coding-loop/FR-043`).
  defp accepted(root) do
    with {:ok, list} <- git(root, ~w(notes --ref=loop-review list)) do
      for line <- String.split(list, "\n", trim: true),
          [note, commit] <- [String.split(line, " ")],
          {:ok, text} <- [git(root, ["cat-file", "blob", note])],
          Regex.match?(@accept, text),
          into: MapSet.new(),
          do: commit
    else
      _ -> MapSet.new()
    end
  end

  defp git(root, args) do
    case System.cmd("git", args, cd: root, stderr_to_stdout: true) do
      {out, 0} -> {:ok, out}
      {out, _} -> {:error, "git #{hd(args)}: #{out |> String.split("\n") |> hd()}"}
    end
  end
end
