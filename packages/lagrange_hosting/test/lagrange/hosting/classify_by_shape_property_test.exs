defmodule Lagrange.Hosting.ClassifyByShapePropertyTest do
  @moduledoc """
  `Provision.classify/1` and `Provision.already_gone?/1` read error structs
  and the mechanism's tags before falling back to text. Over the error terms
  the sandbox tests build, and over generated `NotFound`/`StaleRecord`
  wrappers, they must answer as the text-only versions did.

  The text-only versions are kept below as the oracle, copied from
  `provision.ex` before the struct clauses were added, with a refused host
  capability moved to the host's cause since (`sandbox/FR-302`).
  """
  use ExUnit.Case, async: true
  # guards: unstated -- a sandbox failure is classified by struct or tag before its text
  use ExUnitProperties

  alias Lagrange.Hosting.Provision

  # The failure terms the sandbox tests hand the mechanism or build.
  @test_terms [
    :deliberate_failure,
    :host_unreachable,
    :start_failed,
    :could_not_reach_daemon,
    :running,
    {:could_not_run, :unsupported},
    {:could_not_run, :not_supported},
    {:network_allowlist_refused, {:refused_entries, [{"localhost:5432", :host_alias}]}},
    {:network_allowlist_refused, {:refused_entries, [{"timeout.example.com:443", :host_alias}]}},
    {:network_allowlist_refused, {:refused_entries, [{"169.254.169.254:80", :cloud_metadata}]}},
    {:snapshot, "snap-1", :failed},
    {:incomplete_response, "HTTP/1.1 200"},
    :closed
  ]

  # The tags `classify/1` now reads by shape.
  @tags ~w(template_missing timeout capability_unavailable resource_cap
           econnrefused host_unreachable nxdomain)a

  describe "against the text-only oracle" do
    @tag subject: "Lagrange.Hosting.SandboxRecord/classify-1-agrees"
    property "classify/1 agrees" do
      check all(reason <- reason()) do
        assert Provision.classify(reason) == base_classify(reason)
      end
    end

    @tag subject: "Lagrange.Hosting.SandboxRecord/already-gone-1-agrees"
    property "already_gone?/1 agrees" do
      check all(reason <- reason()) do
        assert Provision.already_gone?(reason) == base_already_gone?(reason)
      end
    end
  end

  @tag subject: "Lagrange.Hosting.SandboxRecord/wrapped-notfound-stalerecord-gone-struct"
  test "a wrapped NotFound or StaleRecord is gone, by struct" do
    for error <- [not_found(), stale_record()] do
      assert Provision.already_gone?(error)
      assert Provision.already_gone?(Ash.Error.to_error_class(error))
    end

    refute Provision.already_gone?(Ash.Error.to_error_class(invalid_attribute()))
  end

  defp reason do
    leaf =
      one_of([
        member_of(@test_terms),
        member_of(@tags),
        map(member_of(@tags), &{&1, "detail"}),
        map(member_of(@tags), &{:error, &1}),
        constant(not_found()),
        constant(stale_record()),
        constant(invalid_attribute())
      ])

    one_of([
      leaf,
      map(list_of(leaf, min_length: 1, max_length: 3), &Ash.Error.to_error_class/1),
      map(leaf, &{:error, &1}),
      list_of(leaf, max_length: 3)
    ])
  end

  defp not_found,
    do:
      Ash.Error.Query.NotFound.exception(
        resource: Lagrange.Hosting.SandboxRecord,
        primary_key: %{id: 1}
      )

  defp stale_record,
    do:
      Ash.Error.Changes.StaleRecord.exception(
        resource: Lagrange.Hosting.SandboxRecord,
        filter: %{id: 1}
      )

  defp invalid_attribute,
    do: Ash.Error.Changes.InvalidAttribute.exception(field: :state, message: "is invalid")

  # ---- The oracle: the text-only versions, as they were. ----

  defp base_classify(reason) do
    flat = inspect(reason, limit: :infinity, printable_limit: :infinity)

    cond do
      refusal = Provision.allowlist_refusal(reason) ->
        {:mechanism_error, ExSandbox.Egress.Allowlist.describe(refusal)}

      String.contains?(flat, "template_missing") ->
        {:template_missing, flat}

      String.contains?(flat, "timeout") or String.contains?(flat, "timed out") ->
        {:timeout, flat}

      String.contains?(flat, "capability_unavailable") or flat == ":no_capacity" ->
        {:mechanism_error, flat}

      String.contains?(flat, "resource_cap") ->
        {:resource_cap, flat}

      String.contains?(flat, "econnrefused") or String.contains?(flat, "host_unreachable") or
          String.contains?(flat, "nxdomain") ->
        {:host_unreachable, flat}

      true ->
        {:mechanism_error, flat}
    end
  end

  defp base_already_gone?(error) do
    flat = inspect(error, limit: :infinity)
    String.contains?(flat, "NotFound") or String.contains?(flat, "StaleRecord")
  end
end
