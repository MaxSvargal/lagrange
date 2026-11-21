defmodule Lagrange.Loop.Dashboard do
  @moduledoc """
  The opening picture of a loop host, read-only: the sections `host`,
  `situation`, `waiting`, `metrics`, `observations`, `proposals` and
  `in_work` in that order, each with its `source` and `as_of`; a failing
  source gives `unavailable` with its first line, and the whole stays under
  24 KB by cutting the longest list to its newest entries
  (`coding-loop/FR-407`).
  """

  alias Gatehouse.OpenSpec.{Land, Metadata, Tree}
  alias Lagrange.Loop.{Claims, Config, HostProfile, Hosts, Inbox, Orchestrator, Status}
  alias Lagrange.Loop.{VerdictReact, Verdicts, Watch}

  @cap 24_000
  @day 86_400

  @doc """
  The sections for the checkout at `root`. `friction:`, `verdicts:` and
  `now:` replace the friction report, the verdict stream path and the clock.
  """
  @spec build(Path.t(), HostProfile.t(), keyword()) :: [map()]
  def build(root, profile, opts \\ []) do
    now = Keyword.get(opts, :now, DateTime.utc_now())
    settings = Gatehouse.OpenSpec.settings(root)

    [
      {"host", "hosts check",
       fn -> Hosts.probe(root, HostProfile.block(profile, Config.load(root))) end},
      {"situation", "brief --orchestrator", fn -> Orchestrator.brief(root).body end},
      {"waiting", "inbox", fn -> Inbox.entries(root, Watch.read(root, settings)) end},
      {"metrics", "metrics --days 7", fn -> metrics(root, now) end},
      {"observations", "verdict stream and gatehouse.report --friction",
       fn -> observations(root, opts) end},
      {"proposals", "open drafts", fn -> drafts(root, settings) end},
      {"in_work", "status --json, ledger lanes, claims and the land queue",
       fn -> in_work(root, profile) end}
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

  defp metrics(root, now) do
    %{
      "current" => Status.metrics(root, 7, now),
      "previous" => Status.metrics(root, 7, DateTime.add(now, -7 * @day, :second))
    }
  end

  defp observations(root, opts) do
    path = Keyword.get_lazy(opts, :verdicts, &Verdicts.path/0)

    friction =
      Keyword.get(opts, :friction, fn -> Gatehouse.Friction.report(root, ["--friction"]) end)

    %{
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

  defp in_work(root, profile) do
    %{
      "runs" => run(fn -> Status.json(root, profile)["loops"] end),
      "lanes" => run(fn -> Orchestrator.list(root, kind: "lane") end),
      "claims" => run(fn -> Claims.read(root) end),
      "landing" => run(fn -> Land.queue(root) end)
    }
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
