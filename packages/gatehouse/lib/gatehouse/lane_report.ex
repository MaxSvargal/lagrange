defmodule Gatehouse.LaneReport do
  @moduledoc """
  A lane's hand-back as a file its state writes (`coding-loop/FR-153`), so
  a refused last call loses nothing. The file is `lagrange/handback.json`
  under the worktree's own git directory (`git rev-parse --git-dir`): no
  commit holds it, `git status` never lists it, and `git worktree remove`
  removes it with the worktree.

  Every write recomputes the fields git and the verdict record
  (`Gatehouse.Verdicts`) give: the lane and its branch, the head, the base
  ref and its sha, the commits over the base, the modified and untracked
  paths, and the verdicts recorded for the head (its tree, or a hand-back's
  merged tree of it). It keeps the notes and every other field, such as
  the task and id fields `gatehouse_openspec` adds with the head they were
  computed at. A write goes through a temporary file and `rename`, so a
  reader never sees a torn file.
  """
  @moduledoc tier: :public

  alias Gatehouse.{Base, Verdicts}

  @kinds ~w(decision question base-finding blocker)

  @type report :: %{String.t() => term()}

  @doc "The note kinds `note/3` takes."
  @spec kinds() :: [String.t()]
  def kinds, do: @kinds

  @doc "The report's absolute path for the worktree at `root`, or nil outside git."
  @spec path(Path.t()) :: Path.t() | nil
  def path(root) do
    case git(root, ["rev-parse", "--git-dir"]) do
      {:ok, dir} -> Path.join([Path.expand(dir, root), "lagrange", "handback.json"])
      :error -> nil
    end
  end

  @doc "The report as last written for the worktree at `root`; `%{}` when none is."
  @spec read(Path.t()) :: report()
  def read(root) do
    with path when is_binary(path) <- path(root),
         {:ok, text} <- File.read(path),
         {:ok, %{} = report} <- JSON.decode(text) do
      report
    else
      _ -> %{}
    end
  end

  @doc """
  Writes the report of the worktree at `root`: the fields git and the
  verdict record give, over the report as last written, with `fields` merged on top.
  Returns the report written.
  """
  @spec write(Path.t(), map()) :: {:ok, report()} | {:error, String.t()}
  def write(root, fields \\ %{}) do
    with path when is_binary(path) <- path(root) || {:error, "#{root} is not a git checkout"} do
      report =
        root
        |> read()
        |> Map.put_new("notes", [])
        |> Map.merge(derived(root))
        |> Map.merge(Map.new(fields, fn {key, value} -> {to_string(key), value} end))

      replace(path, report)
    end
  end

  @doc """
  Appends a note of `kind` (one of `kinds/0`) with `text` and the time to
  the report of the worktree at `root`, recomputing the derived fields.
  """
  @spec note(Path.t(), String.t(), String.t()) :: {:ok, report()} | {:error, String.t()}
  def note(root, kind, text) do
    cond do
      kind not in @kinds ->
        {:error, "note kind #{inspect(kind)} is not one of #{Enum.join(@kinds, ", ")}"}

      String.trim(text) == "" ->
        {:error, "a note needs a text"}

      true ->
        notes = Map.get(read(root), "notes", [])
        entry = %{"kind" => kind, "text" => text, "at" => now()}
        write(root, %{"notes" => notes ++ [entry]})
    end
  end

  # The fields git and the verdict record give for the worktree at `root`:
  # `lane`, `branch`, `head`, `base` (`ref` and `sha`), `commits` (`sha`
  # and `subject`, over the base), `paths` (`modified` and `untracked`) and
  # `verdicts`, each gate's last row for the head with its first finding,
  # or `"none"`.
  defp derived(root) do
    branch = ok(git(root, ["symbolic-ref", "--short", "-q", "HEAD"]))
    head = ok(git(root, ["rev-parse", "HEAD"]))
    ref = Base.ref(root)
    base_sha = ok(git(root, ["rev-parse", "--verify", "-q", ref <> "^{commit}"]))

    %{
      "lane" => lane(branch),
      "branch" => branch,
      "head" => head,
      "base" => %{"ref" => ref, "sha" => base_sha},
      "commits" => commits(root, base_sha, head),
      "paths" => paths(root),
      "verdicts" => verdicts(root, head)
    }
  end

  @doc "The report as lines a person reads."
  @spec describe(report()) :: String.t()
  def describe(report) do
    base = report["base"] || %{}

    [
      "lane: #{report["lane"] || "?"} (branch #{report["branch"] || "detached"})",
      "head: #{report["head"] || "none"}",
      "base: #{base["ref"]} #{base["sha"] || "missing"}",
      list("commits", report["commits"], &"#{&1["sha"]} #{&1["subject"]}"),
      list("modified", get_in(report, ["paths", "modified"]), & &1),
      list("untracked", get_in(report, ["paths", "untracked"]), & &1),
      stamped("tasks", report["tasks"], &task_line/1),
      stamped("ids", report["ids"], & &1),
      verdict_lines(report["verdicts"]),
      handback_line(report["handback"]),
      list("notes", report["notes"], &"#{&1["at"]} #{&1["kind"]}: #{&1["text"]}")
    ]
    |> List.flatten()
    |> Enum.reject(&is_nil/1)
    |> Enum.join("\n")
  end

  defp list(name, nil, _line), do: "#{name}: none"
  defp list(name, [], _line), do: "#{name}: none"
  defp list(name, items, line), do: ["#{name}:" | Enum.map(items, &("  " <> line.(&1)))]

  defp stamped(_name, nil, _line), do: nil

  defp stamped(name, %{"head" => head, "items" => items}, line),
    do: list("#{name} (at #{head})", items, line)

  defp task_line(task) do
    state =
      case task["missing"] do
        [] -> "complete"
        missing -> "missing " <> Enum.join(missing, ", ")
      end

    "#{task["change"]} #{task["id"]} #{state}" <>
      if(task["verify"], do: " - " <> task["verify"], else: "")
  end

  defp verdict_lines("none"), do: "verdicts: none"
  defp verdict_lines(nil), do: "verdicts: none"

  defp verdict_lines(rows),
    do:
      list("verdicts", rows, fn row ->
        "#{row["gate"]} #{row["status"]} on tree #{row["tree"]}" <>
          if(row["finding"], do: ": " <> row["finding"], else: "")
      end)

  defp handback_line(nil), do: nil

  defp handback_line(handback),
    do:
      "hand-back: #{handback["status"]} at #{handback["at"]}" <>
        if(handback["finding"], do: ": " <> handback["finding"], else: "")

  defp lane("lane/" <> name), do: name
  defp lane(branch), do: branch

  defp commits(_root, nil, _head), do: []
  defp commits(_root, _base, nil), do: []

  defp commits(root, base, head) do
    case git(root, ["log", "--format=%H%x09%s", "#{base}..#{head}"]) do
      {:ok, out} ->
        for line <- String.split(out, "\n", trim: true),
            [sha, subject] = pair(line),
            do: %{"sha" => sha, "subject" => subject}

      :error ->
        []
    end
  end

  defp pair(line) do
    case String.split(line, "\t", parts: 2) do
      [sha, subject] -> [sha, subject]
      [sha] -> [sha, ""]
    end
  end

  defp paths(root) do
    rows =
      case System.cmd("git", ["status", "--porcelain", "--untracked-files=all"],
             cd: root,
             stderr_to_stdout: true
           ) do
        {out, 0} -> String.split(out, "\n", trim: true)
        _ -> []
      end

    {untracked, modified} = Enum.split_with(rows, &String.starts_with?(&1, "??"))

    %{
      "modified" => Enum.map(modified, &status_path/1),
      "untracked" => Enum.map(untracked, &status_path/1)
    }
  end

  defp status_path(row) do
    row |> String.slice(3..-1//1) |> String.split(" -> ") |> List.last()
  end

  # Each gate's last row on the head's tree, or a hand-back's row of the
  # head (it records the merged tree, with the head as `commit`).
  defp verdicts(_root, nil), do: "none"

  defp verdicts(root, head) do
    tree = ok(git(root, ["rev-parse", head <> "^{tree}"]))

    rows =
      root
      |> Verdicts.all()
      |> Enum.filter(&(&1["tree"] == tree or &1["commit"] == head))
      |> Enum.group_by(& &1["gate"])
      |> Enum.map(fn {gate, rows} -> {gate, List.last(rows)} end)
      |> Enum.sort()
      |> Enum.map(fn {gate, row} ->
        %{
          "gate" => gate,
          "status" => row["status"],
          "tree" => row["tree"],
          "at" => row["at"],
          "finding" => finding(row["failed"])
        }
      end)

    if rows == [], do: "none", else: rows
  end

  defp finding([%{"step" => step, "finding" => finding} | _]), do: "#{step}: #{finding}"
  defp finding(_none), do: nil

  defp replace(path, report) do
    tmp = "#{path}.#{System.unique_integer([:positive])}.tmp"

    with :ok <- File.mkdir_p(Path.dirname(path)),
         :ok <- File.write(tmp, JSON.encode!(report) <> "\n"),
         :ok <- File.rename(tmp, path) do
      {:ok, report}
    else
      {:error, reason} ->
        File.rm(tmp)
        {:error, "cannot write #{path}: #{:file.format_error(reason)}"}
    end
  end

  defp now, do: DateTime.utc_now() |> DateTime.truncate(:second) |> DateTime.to_iso8601()

  defp ok({:ok, value}), do: value
  defp ok(:error), do: nil

  defp git(dir, args) do
    case System.cmd("git", args, cd: dir, stderr_to_stdout: true) do
      {out, 0} -> {:ok, String.trim(out)}
      _ -> :error
    end
  end
end
