defmodule Lagrange.Loop.Opening do
  @moduledoc """
  The `opening:` block that `brief --orchestrator --opening` prints after
  the brief, read-only: the sections `hosts`, `metrics`, `observations`,
  `proposals`, `questions` and `unfinished` in that order, each with its
  `source` and `as_of`; a failing source gives `unavailable` with its
  first line, and the block stays under 24 KB by cutting the longest list
  to its newest entries (`coding-loop/FR-693`, `FR-697`, `FR-699`).
  """

  alias Gatehouse.OpenSpec.{Metadata, Roadmap, Tree}
  alias Lagrange.Loop.{Config, HostProfile, Hosts, IdleRedAlarm, Inbox, Orchestrator, Status}
  alias Lagrange.Loop.{VerdictReact, Verdicts, Watch}
  alias Lagrange.Loop.Store.TaskRun

  @cap 24_000
  @day 86_400
  @stale_days 2
  @asking ~w(draft approved in-progress)

  @doc """
  The sections for the checkout at `root`. `friction:`, `verdicts:`,
  `now:`, `base:`, and `env:` with `host_cmd:` of `Hosts.check/3` replace
  the friction report, the verdict stream path, the clock, the base ref
  and the hosts' environment.
  """
  @spec build(Path.t(), HostProfile.t(), keyword()) :: [map()]
  def build(root, profile, opts \\ []) do
    now = Keyword.get(opts, :now, DateTime.utc_now())
    settings = Gatehouse.OpenSpec.settings(root)

    [
      {"hosts", "hosts check", fn -> hosts(root, profile, opts) end},
      {"metrics", "metrics --days 7", fn -> metrics(root, now) end},
      {"observations", "idle-red check, verdict stream and gatehouse.report --friction",
       fn -> observations(root, opts) end},
      {"proposals", "open drafts", fn -> drafts(root, settings) end},
      {"questions", "inbox and ## Open Questions of open designs, less ledger answers",
       fn -> questions(root, settings) end},
      {"unfinished", "roadmap, unmerged branches and parked runs",
       fn -> unfinished(root, settings, now, opts) end}
    ]
    |> Enum.map(fn {name, source, fun} ->
      %{
        "section" => name,
        "source" => source,
        "as_of" => DateTime.to_iso8601(now),
        "data" => run(fun)
      }
    end)
    |> fit()
  end

  defp hosts(root, profile, opts) do
    here = Hosts.probe(root, HostProfile.block(profile, Config.load(root)))

    [%{"name" => "here", "state" => "ready", "probe" => here}] ++
      Hosts.check(root, nil, Keyword.take(opts, [:env, :host_cmd]))
  end

  defp metrics(root, now) do
    %{
      "current" => Status.metrics(root, 7, now),
      "previous" => Status.metrics(root, 7, DateTime.add(now, -7 * @day, :second)),
      "missed" =>
        for(
          row <- Status.by_change(root, 7, now),
          row["misses"] != [],
          do: %{"change" => row["change"], "misses" => row["misses"]}
        )
    }
  end

  defp observations(root, opts) do
    path = Keyword.get_lazy(opts, :verdicts, &Verdicts.path/0)

    friction =
      Keyword.get(opts, :friction, fn -> Gatehouse.Friction.report(root, ["--friction"]) end)

    %{
      "idle_red" => run(fn -> IdleRedAlarm.standing(root, path) end),
      "verdicts" => run(fn -> unread(path) end),
      "friction" => run(fn -> friction.() |> causes() end)
    }
  end

  defp unread(path) do
    acted = Map.keys(VerdictReact.state(path <> ".react")["acted"])

    path
    |> Verdicts.read()
    |> Enum.reject(fn row -> Enum.any?(acted, &String.starts_with?(&1, row["id"])) end)
    |> Enum.take(-10)
  end

  defp causes(text) do
    text
    |> String.split("\n")
    |> Enum.filter(&String.starts_with?(&1, "| `"))
    |> Enum.take(5)
  end

  defp drafts(root, settings) do
    for change <- Tree.load(root, settings).changes,
        Metadata.text(change.metadata, "status") == "draft" do
      %{
        "change" => change.id,
        "stream" => Metadata.text(change.metadata, "stream"),
        "created" => Metadata.text(change.metadata, "created"),
        "evidence" => evidence(Path.join([root, change.dir, "proposal.md"]))
      }
    end
    |> Enum.sort_by(&{&1["created"] || "", &1["change"]}, :desc)
  end

  defp evidence(path) do
    with {:ok, text} <- File.read(path) do
      text |> String.split("\n") |> Enum.find(&String.starts_with?(&1, "Evidence:"))
    else
      _ -> nil
    end
  end

  defp questions(root, settings) do
    asked =
      for entry <- Orchestrator.list(root, kind: "decision"), into: MapSet.new(), do: entry.key

    inbox =
      for entry <- Inbox.entries(root, Watch.read(root, settings)),
          entry.addressee == "person" do
        %{
          "kind" => entry.kind,
          "change" => entry.change,
          "question" => entry.reason,
          "source" => entry.evidence,
          "blocks" => entry.change
        }
      end

    designs =
      for change <- Tree.load(root, settings).changes,
          Metadata.text(change.metadata, "status") in @asking,
          path = Path.join([change.dir, "design.md"]),
          {text, line} <- open_questions(Path.join(root, path)),
          key = question_key(change.id, text),
          not MapSet.member?(asked, key) do
        %{
          "kind" => "open_question",
          "change" => change.id,
          "question" => text,
          "source" => "#{path}:#{line}",
          "key" => key,
          "blocks" => change.id
        }
      end

    inbox ++ designs
  end

  defp question_key(change, text) do
    hash = :crypto.hash(:sha, text) |> Base.encode16(case: :lower) |> binary_part(0, 8)
    "question:#{change}:#{hash}"
  end

  defp open_questions(path) do
    case File.read(path) do
      {:ok, text} -> text |> String.split("\n") |> Enum.with_index(1) |> bullets()
      _ -> []
    end
  end

  defp bullets(lines) do
    lines
    |> Enum.drop_while(fn {line, _} -> not Regex.match?(~r/^##\s+Open Questions\s*$/, line) end)
    |> Enum.drop(1)
    |> Enum.take_while(fn {line, _} -> not String.starts_with?(line, "#") end)
    |> Enum.chunk_while(
      nil,
      fn
        {"- " <> text, n}, nil -> {:cont, {text, n}}
        {"- " <> text, n}, acc -> {:cont, acc, {text, n}}
        {"  " <> more, _}, {text, n} -> {:cont, {text <> " " <> String.trim(more), n}}
        _, acc -> {:cont, acc}
      end,
      fn
        nil -> {:cont, nil}
        acc -> {:cont, acc, nil}
      end
    )
    |> Enum.reject(&is_nil/1)
    |> Enum.map(fn {text, n} -> {String.trim(text), n} end)
  end

  defp unfinished(root, settings, now, opts) do
    roadmap = Roadmap.build(root, settings)

    changes =
      for row <- Enum.sort_by(roadmap.changes, &{&1.wave || :infinity, &1.id}),
          row.status == "in-progress" do
        %{
          "kind" => "change",
          "change" => row.id,
          "open_tasks" => row.tasks.total - row.tasks.ticked,
          "act" => "run #{row.id}"
        }
      end

    runs = Ash.read!(Ash.Query.for_read(TaskRun, :in_repo, %{repo_root: root}))

    parked =
      for run <- runs, run.state == :waiting do
        %{
          "kind" => "parked",
          "run" => run.id,
          "change" => run.change,
          "task" => run.task,
          "ask" => run.ask,
          "act" => "answer #{String.slice(run.id, 0, 8)}"
        }
      end

    changes ++ branches(root, runs, now, opts) ++ parked
  end

  defp branches(root, runs, now, opts) do
    named =
      MapSet.new(
        Enum.map(runs, & &1.branch) ++
          for(
            e <- Orchestrator.list(root, kind: "lane"),
            b = (e.data || %{})["branch"],
            is_binary(b),
            do: b
          )
      )

    base = Keyword.get_lazy(opts, :base, fn -> Gatehouse.Base.ref(root) end)
    format = "%(refname:short) %(committerdate:unix)"

    {out, 0} =
      System.cmd(
        "git",
        ["-C", root, "for-each-ref", "--no-merged", base, "--format", format, "refs/heads"],
        stderr_to_stdout: true
      )

    for line <- String.split(out, "\n", trim: true),
        [branch, at] = String.split(line, " "),
        MapSet.member?(named, branch),
        days = div(DateTime.to_unix(now) - String.to_integer(at), @day),
        days >= @stale_days do
      %{
        "kind" => "branch",
        "branch" => branch,
        "days" => days,
        "act" => "land or close #{branch}"
      }
    end
  end

  defp run(fun) do
    plain(fun.())
  rescue
    error -> %{"unavailable" => error |> Exception.message() |> first()}
  end

  defp first(text), do: text |> String.split("\n", trim: true) |> List.first("")

  defp plain(%DateTime{} = value), do: DateTime.to_iso8601(value)
  defp plain(%NaiveDateTime{} = value), do: NaiveDateTime.to_iso8601(value)
  defp plain(%Date{} = value), do: Date.to_iso8601(value)

  defp plain(%_{} = struct),
    do: struct |> Map.from_struct() |> Map.drop([:__meta__, :__metadata__]) |> plain()

  defp plain(%{} = map), do: Map.new(map, fn {k, v} -> {to_string(k), plain(v)} end)
  defp plain(list) when is_list(list), do: Enum.map(list, &plain/1)
  defp plain(tuple) when is_tuple(tuple), do: tuple |> Tuple.to_list() |> plain()

  defp plain(value)
       when is_binary(value) or is_number(value) or is_boolean(value) or is_nil(value),
       do: value

  defp plain(value) when is_atom(value), do: Atom.to_string(value)
  defp plain(value), do: inspect(value)

  defp fit(sections) do
    with true <- size(sections) >= @cap,
         [_ | _] = cuttable <- Enum.filter(sections, &(is_list(&1["data"]) and &1["data"] != [])) do
      longest = Enum.max_by(cuttable, &size/1)
      fit(Enum.map(sections, &if(&1 == longest, do: halve(&1), else: &1)))
    else
      _ -> sections
    end
  end

  defp halve(%{"data" => data} = section) do
    keep = div(length(data), 2)

    section
    |> Map.put("data", Enum.take(data, keep))
    |> Map.update("cut", length(data) - keep, &(&1 + length(data) - keep))
  end

  defp size(value), do: byte_size(JSON.encode!(value))
end
