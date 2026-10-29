defmodule Lagrange.Hosting.HostRequest.Changes.Record do
  @moduledoc """
  Decides what one `:record` writes, under the project's advisory lock:
  the count and times, whether the host is granted now, and whether a new
  host fits under the cap.

  A host no grant covers is granted as an `:agent` grant in the same
  transaction, and the row is allowed. One the platform would refuse to grant
  (a private or reserved address, say), or any literal address, is recorded
  open, ungranted: a person may still allow it. A host a person revoked (its
  row, or its host's every-port row, `:dismissed`) stays revoked.

  The values are computed here rather than as atomic upsert expressions
  because the cap is a count over other rows, which an `ON CONFLICT` update
  cannot see. The lock is taken inside the action's transaction and held to
  its commit, so the row read here is the row the upsert replaces.
  """
  use Ash.Resource.Change

  require Ash.Query

  alias Lagrange.Hosting.AdvisoryLock
  alias Lagrange.Hosting.HostRequest
  alias Lagrange.Hosting.ReservedAddress

  @impl true
  def change(changeset, _opts, _context) do
    seen_at = Ash.Changeset.get_argument(changeset, :seen_at) || DateTime.utc_now()
    count = Ash.Changeset.get_argument(changeset, :count)

    # A first sighting's row, set before the hook because Ash checks required
    # attributes before any hook runs. The hook replaces it when the row exists.
    changeset
    |> Ash.Changeset.force_change_attributes(%{
      count: count,
      first_seen_at: seen_at,
      last_seen_at: seen_at,
      state: :allowed,
      decided_at: DateTime.utc_now()
    })
    |> Ash.Changeset.before_action(fn changeset ->
      project_ref = Ash.Changeset.get_attribute(changeset, :project_ref)

      AdvisoryLock.with_project(project_ref, fn ->
        decide(changeset, project_ref, seen_at, count)
      end)
    end)
    |> Ash.Changeset.after_action(&grant/2)
  end

  defp decide(changeset, project_ref, seen_at, count) do
    host = Ash.Changeset.get_attribute(changeset, :host)
    port = Ash.Changeset.get_attribute(changeset, :port)
    run_ref = Ash.Changeset.get_attribute(changeset, :run_ref)
    rows = rows(project_ref, host, port)
    existing = Enum.find(rows, &(&1.port == port))
    revoked? = Enum.any?(rows, &(&1.state == :dismissed))
    covered? = covered?(project_ref, host, port)
    grant? = not revoked? and not covered? and grantable?(project_ref, host, port)

    case existing do
      nil ->
        if held(project_ref) < HostRequest.cap(),
          do:
            changeset
            |> Ash.Changeset.put_context(:grant?, grant?)
            |> opened(grant? or covered?),
          else:
            Ash.Changeset.add_error(changeset,
              field: :host,
              message: "the project already holds #{HostRequest.cap()} requested hosts"
            )

      row ->
        changeset
        |> Ash.Changeset.put_context(:grant?, grant?)
        |> Ash.Changeset.force_change_attributes(%{
          count: row.count + count,
          last_seen_at: later(row.last_seen_at, seen_at),
          state: state(row, grant? or covered?),
          decided_at: if(grant?, do: DateTime.utc_now(), else: row.decided_at),
          run_ref: if(grant?, do: run_ref || row.run_ref, else: row.run_ref),
          reason: Ash.Changeset.get_attribute(changeset, :reason) || row.reason
        })
    end
  end

  defp state(%{state: :dismissed}, _held?), do: :dismissed
  defp state(_row, true), do: :allowed
  defp state(_row, false), do: :open

  defp opened(changeset, true), do: changeset

  defp opened(changeset, false),
    do: Ash.Changeset.force_change_attributes(changeset, %{state: :open, decided_at: nil})

  defp rows(project_ref, host, port) do
    HostRequest
    |> Ash.Query.filter(
      project_ref == ^project_ref and host == ^host and (port == ^port or is_nil(port))
    )
    |> Ash.read!(authorize?: false)
  end

  defp covered?(project_ref, host, port) do
    Lagrange.Hosting.NetworkGrant
    |> Ash.Query.filter(
      project_ref == ^project_ref and kind == :host and host == ^host and
        (is_nil(port) or port == ^port)
    )
    |> Ash.exists?(authorize?: false)
  end

  defp grantable?(project_ref, host, port) do
    not ReservedAddress.literal?(host) and
      Lagrange.Hosting.NetworkGrant
      |> Ash.Changeset.for_create(:grant, grant_params(project_ref, host, port),
        authorize?: false
      )
      |> Map.fetch!(:valid?)
  end

  defp grant_params(project_ref, host, port),
    do: %{project_ref: project_ref, kind: :host, host: host, port: port, source: :agent}

  defp grant(%{context: %{grant?: true}}, request) do
    params = grant_params(request.project_ref, request.host, request.port)

    case Lagrange.Hosting.grant_network(params, authorize?: false) do
      {:ok, _grant} -> {:ok, request}
      {:error, error} -> {:error, error}
    end
  end

  defp grant(_changeset, request), do: {:ok, request}

  defp held(project_ref) do
    HostRequest
    |> Ash.Query.filter(project_ref == ^project_ref and state != :dismissed)
    |> Ash.count!(authorize?: false)
  end

  defp later(a, b), do: if(DateTime.compare(a, b) == :lt, do: b, else: a)
end
