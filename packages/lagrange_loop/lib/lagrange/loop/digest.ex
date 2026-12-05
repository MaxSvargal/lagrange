defmodule Lagrange.Loop.Digest do
  @moduledoc """
  What `mix lagrange.loop digest` answers (`coding-loop/FR-2041`): the
  check-in read with its cursor left in place, whether the person is at
  the loop, the last `vitals` entry and its drift figures (`coding-loop/FR-2046`), the open plan items, the approved
  queue in the watch's order, the claimed changes, the running gates and
  the estimates to a green base and to a staging deploy. Each section
  carries `source`, the record it was read from. It writes nothing.
  """
  @moduledoc tier: :internal

  alias Lagrange.Loop.{Attended, Checkin, Claims, Orchestrator, Vitals, Watch}

  @doc """
  The digest of `root` at `:now` as a map of string keys. Options: `:seams`
  (the `Vitals.running/2` seams), `:checkin` (the `Checkin.run/1` options)
  and `:claims` (`root -> %{change => holder}`, default `Claims.read/1`).
  """
  @spec read(Path.t(), keyword()) :: map()
  def read(root, opts \\ []) do
    now = Keyword.get_lazy(opts, :now, &DateTime.utc_now/0)
    checkin = Keyword.merge(opts[:checkin] || [], now: now, store: false)
    claims = (opts[:claims] || (&Claims.read/1)).(root)

    gates =
      root
      |> Vitals.running(now: now, seams: opts[:seams] || [])
      |> Enum.filter(&(&1["source"] == "gate"))

    %{
      "checkin" => %{
        "source" => "checkin, cursor left in place",
        "report" => Checkin.run(checkin)
      },
      "attended" => %{
        "source" => "events: the person's last act",
        "state" => Attended.state(root, now: now) |> Atom.to_string()
      },
      "vitals" => %{"source" => "ledger: the newest vitals entry", "entry" => last_vitals(root)},
      "drift" => %{
        "source" => "ledger: the newest vitals entry's drift figures",
        "figures" => drift(root)
      },
      "plan" => %{"source" => "ledger: plan entries not done", "items" => plan(root)},
      "queue" => %{
        "source" => "watch: approved changes in start order",
        "changes" => Watch.approved(root)
      },
      "started" => %{
        "source" => "claims: changes claimed and not landed",
        "changes" =>
          for(
            {change, holder} <- Enum.sort(claims),
            do: %{"change" => change, "holder" => holder}
          )
      },
      "gates" => %{"source" => "ledger gate runs against the 7-day seat history", "runs" => gates},
      "estimates" => estimates(gates)
    }
  end

  defp last_vitals(root) do
    case Enum.max_by(
           Orchestrator.list(root, kind: "vitals"),
           &DateTime.to_unix(&1.inserted_at, :microsecond),
           fn -> nil end
         ) do
      nil -> nil
      e -> %{"key" => e.key, "text" => e.text, "at" => DateTime.to_iso8601(e.inserted_at)}
    end
  end

  defp drift(root) do
    case Enum.max_by(
           Enum.filter(Orchestrator.list(root, kind: "vitals"), &(&1.data || %{})["drift"]),
           &DateTime.to_unix(&1.inserted_at, :microsecond),
           fn -> nil end
         ) do
      nil -> nil
      e -> e.data["drift"]
    end
  end

  defp plan(root) do
    for e <- Orchestrator.list(root, kind: "plan"),
        e.state != "done",
        do: %{
          "key" => e.key,
          "text" => e.text,
          "state" => e.state,
          "due" => (e.data || %{})["due"]
        }
  end

  defp estimates(gates) do
    green =
      case Enum.filter(gates, & &1["median_s"]) do
        [] ->
          %{"run" => nil, "text" => "no run"}

        timed ->
          g = Enum.max_by(timed, &(&1["median_s"] - &1["elapsed_s"]))
          left = max(g["median_s"] - g["elapsed_s"], 0)

          %{
            "run" => g["run"],
            "kind" => g["kind"],
            "remaining_s" => left,
            "text" => "#{div(left, 60)} min, after #{g["kind"]} #{g["run"]}"
          }
      end

    %{
      "source" => "the running gate's 7-day median less its elapsed time",
      "green" => green,
      "staging" => %{
        "after" => green["run"],
        "text" =>
          "to green, then a staging deploy of unmeasured length: staging_deployed events carry no duration"
      }
    }
  end

  defp drift_line(nil), do: "none"

  defp drift_line(f),
    do:
      "unlinked #{f["share"]} (#{f["unlinked"]} of #{f["changes"]} changes), " <>
        "off target #{Enum.map_join(f["off_target"], ", ", & &1["goal"])}, " <>
        "unmeasured #{Enum.join(f["unmeasured"], ", ")}, #{length(f["past_due"])} plan items past due"

  @doc "The digest as lines."
  @spec format(map()) :: String.t()
  def format(d) do
    lines =
      [
        String.trim_trailing(Checkin.format(d["checkin"]["report"])),
        "attended: #{d["attended"]["state"]}",
        "vitals: " <> (((e = d["vitals"]["entry"]) && "#{e["key"]} #{e["text"]}") || "none"),
        "drift: " <> drift_line(d["drift"]["figures"]),
        section(
          "plan",
          d["plan"]["items"],
          &"  #{&1["key"]} due #{&1["due"] || "unset"}: #{&1["text"]}"
        ),
        section("queue", d["queue"]["changes"], &"  #{&1}"),
        section("started", d["started"]["changes"], &"  #{&1["change"]} by #{&1["holder"]}"),
        section(
          "gates",
          d["gates"]["runs"],
          &"  #{&1["kind"]} #{&1["run"]} #{div(&1["elapsed_s"], 60)} min, median #{median(&1)}"
        ),
        "to green: #{d["estimates"]["green"]["text"]}",
        "to staging: #{d["estimates"]["staging"]["text"]}"
      ]

    Enum.join(List.flatten(lines), "\n") <> "\n"
  end

  defp median(%{"median_s" => nil}), do: "unmeasured"
  defp median(%{"median_s" => s}), do: "#{div(s, 60)} min"

  defp section(name, [], _line), do: "#{name}: none"
  defp section(name, rows, line), do: ["#{name}:" | Enum.map(rows, line)]
end
