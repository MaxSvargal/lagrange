defmodule Lagrange.Hosting.Routing.Telemetry do
  @moduledoc """
  What routing emits, and why each event exists.

  ## Events

  | Event | When | Metadata |
  |---|---|---|
  | `[:lagrange, :routing, :authorization, decision]` | every `ask` answer | `hostname`, `tenant_id`, `reason` |
  | `[:lagrange, :routing, :issuance, :failed]` | issuance did not complete | `hostname`, `fault` |
  | `[:lagrange, :routing, :issuance, :seen]` | a node marks a confirmed issuance seen, its own or another's | `hostname` |
  | `[:lagrange, :routing, :authorization_records, :pruned]` | retention runs | `count`, `cutoff` |
  | `[:lagrange, :routing, :caddy, :reconciled]` | a Caddy reconcile pass finishes | `registered`, `failed` |
  | `[:lagrange, :routing, :domain_verification, :refused]` | a verification attempt fails, or a promotion can't complete | `reason`, `hostname`, `tenant_id`, `environment_id` |
  | `[:lagrange, :routing, :domain_verification, :verified]` | a domain proves control and is promoted | `proof`, `hostname`, `tenant_id`, `environment_id` |
  | `[:lagrange, :routing, :domain_verification, :expired]` | an unverified registration is destroyed past its window | `hostname`, `tenant_id`, `environment_id` |
  | `[:lagrange, :routing, :request_activity, :failed]` | a Caddy metrics scrape can't be read | `reason` |
  | `[:lagrange, :routing, :request_activity, :scraped]` | a Caddy metrics scrape completes | `hosts`, `active_hosts`, `recorded`, `authoritative?` |

  The decision event is emitted per *decision* rather than per refusal, so a
  rate can be computed. A counter that only moved on failure cannot distinguish
  "no refusals" from "no traffic".

  ## An unreachable authority is not a routing fault

  These two produce the same visible symptom -- a domain that will not
  load -- and need opposite responses:

  | Fault | Means | Response |
  |---|---|---|
  | `:authority_unreachable` | the CA cannot be contacted | wait; existing certificates keep serving |
  | `:routing_fault` | the platform cannot route the hostname | investigate the platform |

  Collapsing them sends someone to debug routing during a CA outage,
  while the actual condition -- new domains cannot be issued, existing
  ones are fine -- goes unnamed. `classify_fault/1` is the one place
  that distinction is made.

  `:lookup_failed` is a routing fault, not an authority one: the
  platform could not determine the answer. Alert on it: a rising rate
  means first-time visitors are turned away, and a refused handshake
  logs nothing.
  """
  @moduledoc tier: :public

  @doc """
  Emits an issuance outcome, classifying the fault so the
  authority/routing distinction survives into the metric.
  """
  @spec issuance_failed(String.t(), term()) :: :ok
  def issuance_failed(hostname, reason) do
    fault = classify_fault(reason)

    :telemetry.execute(
      [:lagrange, :routing, :issuance, :failed],
      %{count: 1},
      %{hostname: hostname, fault: fault, reason: reason}
    )
  end

  @doc """
  Which kind of fault a reason represents.

  Returns `:authority_unreachable` or `:routing_fault` -- see the
  moduledoc on why the two must not be collapsed.
  """
  @spec classify_fault(term()) :: :authority_unreachable | :routing_fault
  def classify_fault(reason)

  # Transport-level failures reaching the CA. Nothing about the platform's own
  # state is wrong when these occur.
  def classify_fault(:timeout), do: :authority_unreachable
  def classify_fault(:econnrefused), do: :authority_unreachable
  def classify_fault(:nxdomain), do: :authority_unreachable
  def classify_fault(:ehostunreach), do: :authority_unreachable
  def classify_fault(:enetunreach), do: :authority_unreachable
  def classify_fault({:acme_unreachable, _}), do: :authority_unreachable
  def classify_fault(%{reason: reason}), do: classify_fault(reason)

  # The default is `:routing_fault`: an unrecognised fault reported as
  # the authority's tells an operator to wait for a recovery that never
  # comes.
  def classify_fault(_other), do: :routing_fault

  @doc """
  Every event this feature emits. Exposed so observability can attach
  without duplicating the list, and so a test can assert none was
  dropped.
  """
  @spec events() :: [[atom()]]
  def events do
    decisions =
      for decision <- [
            :authorized,
            :unregistered,
            :tenant_inactive,
            :registration_uncertain,
            :lookup_failed,
            :paced
          ] do
        [:lagrange, :routing, :authorization, decision]
      end

    decisions ++
      [
        [:lagrange, :routing, :issuance, :failed],
        [:lagrange, :routing, :issuance, :seen],
        [:lagrange, :routing, :authorization_records, :pruned],
        [:lagrange, :routing, :caddy, :reconciled],
        [:lagrange, :routing, :edge, :pushed],
        [:lagrange, :routing, :domain_verification, :refused],
        [:lagrange, :routing, :domain_verification, :verified],
        [:lagrange, :routing, :domain_verification, :expired],
        [:lagrange, :routing, :request_activity, :failed],
        [:lagrange, :routing, :request_activity, :scraped]
      ]
  end
end
