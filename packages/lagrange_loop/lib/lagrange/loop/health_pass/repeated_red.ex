defmodule Lagrange.Loop.HealthPass.RepeatedRed do
  @moduledoc """
  The repeated red check of the health pass (`coding-loop/FR-12242`): since a
  repository's last green gate run, `same_reds` finished reds in a row of at
  least two changes with one first-error signature, each outside its change's
  files, are one `gate:repeat:REPO` finding until the next green run.
  """
  @moduledoc tier: :internal

  require Ash.Query

  alias Lagrange.Loop.Steward.Repository
  alias Lagrange.Loop.Store.Event

  @days 7
  @newest 200

  @doc "The findings of the gate runs of the repositories at `roots` up to `now`."
  @spec findings([Path.t()], DateTime.t(), keyword()) :: [map()]
  def findings(roots, now, limits) do
    roots
    |> reds(DateTime.add(now, -@days * 86_400))
    |> Enum.group_by(&Repository.name(&1.repo_root))
    |> Enum.sort()
    |> Enum.flat_map(fn {repo, reds} ->
      reds
      |> Enum.chunk_by(&{&1.data["signature"], &1.data["outside"]})
      |> Enum.find(&repeated?(&1, limits[:same_reds]))
      |> List.wrap()
      |> finding(repo)
    end)
  end

  # The finished reds after each root's last green, newest first.
  defp reds(roots, since) do
    Event
    |> Ash.Query.filter(
      repo_root in ^roots and kind == "gate_run" and inserted_at >= ^since and
        data[:class] != "green" and data[:outcome] != "capped" and
        fragment(
          "not exists (select 1 from events g where g.repo_root = ? and g.kind = 'gate_run' and g.inserted_at >= ? and g.seq > ? and g.data->>'class' = 'green')",
          repo_root,
          ^since,
          seq
        )
    )
    |> Ash.Query.sort(seq: :desc)
    |> Ash.Query.limit(@newest)
    |> Ash.read!()
  end

  defp repeated?([%{data: data} | _] = reds, bound),
    do: data["outside"] == true and length(reds) >= bound and length(changes(reds)) > 1

  defp changes(reds), do: reds |> Enum.map(& &1.change) |> Enum.uniq() |> Enum.sort()

  defp finding([], _repo), do: []

  defp finding(reds, repo) do
    first = List.last(reds).data
    seats = reds |> Enum.map(&seat(&1.data["route"])) |> Enum.uniq() |> Enum.sort()

    [
      %{
        key: "gate:repeat:" <> repo,
        cause:
          "#{length(reds)} gate runs of #{repo} in a row failed for one reason " <>
            "(#{first["class"]} #{first["cause"]}, signature #{first["signature"]}): " <>
            "#{first["first_error"]}; changes #{Enum.join(changes(reds), ", ")}; " <>
            "seats #{Enum.join(seats, ", ")}",
        evidence: first["log"] || "gate_run events of #{repo}",
        act: "fix the named cause on those seats or on main; no change of the list owns it"
      }
    ]
  end

  defp seat(%{"seat" => seat}) when is_binary(seat), do: seat
  defp seat(_route), do: "local"
end
