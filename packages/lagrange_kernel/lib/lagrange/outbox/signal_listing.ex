defmodule Lagrange.Outbox.SignalListing do
  @moduledoc """
  Every `Ash.Signals` listener with its emitter, the two domains and its
  commit point (`platform/FR-122`), as `mix lagrange.signals` lists and
  checks them. The inline delivery runs a listener in its emitter's
  commit; `AshOban.Signals` runs it after the commit; any other delivery
  is listed as unknown. An inline listener in a domain other than its
  emitter's is a finding: same-commit work across domains is a Reactor.
  """
  @moduledoc tier: :internal

  @inline Ash.Signals.Delivery.Inline

  @typedoc "One listener of one emitter; `emitter` is nil when no resource emits the signal."
  @type row :: %{
          signal: String.t(),
          emitter: String.t() | nil,
          emitter_domain: module() | nil,
          listener: String.t(),
          listener_domain: module() | nil,
          delivery: module(),
          commit_point: :same_commit | :after_commit | :unknown
        }

  @doc """
  The rows of every listener `Ash.Signals.Registry` finds, with the
  emitters in `resources` and in the listening resources.
  """
  @spec rows([Ash.Resource.t()]) :: [row()]
  def rows(resources) do
    for entry <- Ash.Signals.Graph.build(resources: resources),
        listener <- entry.listeners,
        emitter <- emitters(entry) do
      {delivery, _opts} = listener.delivery

      %{
        signal: "#{inspect(entry.signal_module)}.#{entry.signal.name}",
        emitter: emitter && "#{inspect(emitter.resource)}.#{emitter.action}",
        emitter_domain: emitter && Ash.Resource.Info.domain(emitter.resource),
        listener: "#{inspect(listener.resource)}.#{listener.name}",
        listener_domain: Ash.Resource.Info.domain(listener.resource),
        delivery: delivery,
        commit_point: commit_point(delivery)
      }
    end
  end

  @doc "The rows whose listener runs in the commit of an emitter in another domain."
  @spec cross_domain([row()]) :: [row()]
  def cross_domain(rows) do
    Enum.filter(rows, fn row ->
      row.commit_point == :same_commit and row.emitter_domain not in [nil, row.listener_domain]
    end)
  end

  @doc """
  Checks `rows` against `allowed`, a set of `{listener, emitter}`: `:ok`,
  or `{:error, lines}` naming each new finding and each allowance entry no
  finding matches, so the allowance only shrinks.
  """
  @spec check([row()], MapSet.t({String.t(), String.t()})) :: :ok | {:error, [String.t()]}
  def check(rows, allowed) do
    findings = cross_domain(rows)
    found = MapSet.new(findings, &{&1.listener, &1.emitter})

    new =
      for row <- findings, not MapSet.member?(allowed, {row.listener, row.emitter}) do
        "#{row.listener} (#{inspect(row.listener_domain)}) runs inline in the commit of " <>
          "#{row.emitter} (#{inspect(row.emitter_domain)}): deliver it with AshOban.Signals, " <>
          "or make the operation a Reactor"
      end

    stale =
      for {listener, emitter} <- allowed |> MapSet.difference(found) |> Enum.sort(),
          do: "no longer found, drop the line: #{listener}\t#{emitter}"

    if new == [] and stale == [], do: :ok, else: {:error, new ++ stale}
  end

  @doc "The rows as tab-separated lines under a header, sorted by listener."
  @spec format([row()]) :: String.t()
  def format(rows) do
    header = ~w(listener domain emitter emitter_domain delivery commit_point)

    lines =
      for row <- Enum.sort_by(rows, &{&1.listener, &1.emitter}) do
        [
          row.listener,
          inspect(row.listener_domain),
          row.emitter || "-",
          if(row.emitter_domain, do: inspect(row.emitter_domain), else: "-"),
          inspect(row.delivery),
          commit_text(row.commit_point)
        ]
      end

    Enum.map_join([header | lines], "\n", &Enum.join(&1, "\t")) <> "\n"
  end

  defp emitters(%{emitters: []}), do: [nil]
  defp emitters(%{emitters: emitters}), do: emitters

  defp commit_point(@inline), do: :same_commit
  defp commit_point(AshOban.Signals), do: :after_commit
  defp commit_point(_delivery), do: :unknown

  defp commit_text(:same_commit), do: "same commit"
  defp commit_text(:after_commit), do: "after commit"
  defp commit_text(:unknown), do: "unknown"
end
