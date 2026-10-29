defmodule Lagrange.Assets.WritePathTest do
  @moduledoc """
  The two-phase write and the two-phase removal (`store-project-assets` D3,
  `assets/FR-002`, `assets/FR-004`, `assets/FR-006`).

  ⚠️ The object store here is an **injected transport**, not Garage. What these
  tests grade is the sequencing and what survives each failure -- questions a
  real store answers no better, and several of which (a put that fails, a
  delete that fails) it will not answer on demand at all. That the bytes
  actually round-trip through a real store is contract scenario
  `assets/store-project-assets/S5`, which runs against the container.
  """
  use Lagrange.Platform.DataCase, async: true

  import Lagrange.TestKit.Context, only: [scope_for: 1]

  alias Lagrange.Assets
  alias Lagrange.Storage.Objects
  alias Lagrange.Platform.TestSupport.Generators

  # Smallest legal PNG header; `Lagrange.Storage.Content` decides from the leading
  # bytes, so this is a PNG as far as the content check is concerned.
  @png <<0x89, "PNG\r\n", 0x1A, "\n", 0, 0, 0, 13, "IHDR">>

  # A Mach-O header. Not text, not one of the five accepted binary formats --
  # the refusal case, and named `.png` so the filename is visibly not what
  # decided.
  @disguised <<0xCF, 0xFA, 0xED, 0xFE, 7, 0, 0, 1, 3, 0, 0, 0>>

  setup do
    tenant = Generators.Tenancy.active_tenant()
    scope = scope_for(tenant.id)

    project =
      Lagrange.Platform.TestSupport.Projects.project(owner_ref: tenant.id, name: "write-path")

    %{tenant: tenant, scope: scope, project: project, store: start_store()}
  end

  describe "store_upload/4" do
    @tag subject: "Lagrange.Assets/records-media-type-bytes-marks"
    test "records the media type the bytes are and marks the row stored",
         %{scope: scope, project: project, store: store} do
      assert {:ok, asset} =
               Assets.store_upload(project.id, "notes.txt", @png,
                 scope: scope,
                 transport: store.transport
               )

      assert asset.state == :stored
      assert asset.media_type == "image/png"
      assert asset.filename == "notes.txt"
      assert asset.byte_size == byte_size(@png)
      assert asset.stored_at

      # The object landed under the key the row names, and the
      # key is the derived one rather than anything the caller could influence.
      {:ok, key} = Objects.key(asset)
      assert asset.key == key
      assert %{body: @png, content_type: "image/png"} = fetch(store, key)
    end

    @tag subject: "Lagrange.Assets/listed-project-once-stored"
    test "is listed for its project once stored",
         %{scope: scope, project: project, store: store} do
      {:ok, asset} =
        Assets.store_upload(project.id, "notes.md", "# Notes\n",
          scope: scope,
          transport: store.transport
        )

      assert [%{id: listed}] = Assets.list_assets_for_project!(project.id, scope: scope)
      assert listed == asset.id
    end

    # `assets/FR-002/S2`. The row is the half a validation-shaped implementation
    # would still write, so it is asserted separately from the object.
    @tag subject: "Lagrange.Assets/refused-bytes-leave-row-object"
    test "refused bytes leave no row and no object",
         %{scope: scope, project: project, store: store} do
      assert {:error, {:unsupported_content, :unrecognised}} =
               Assets.store_upload(project.id, "logo.png", @disguised,
                 scope: scope,
                 transport: store.transport
               )

      assert Assets.list_assets!(scope: scope) == []
      assert writes(store) == []
    end

    @tag subject: "Lagrange.Assets/svg-refused-name"
    test "an SVG is refused by name", %{scope: scope, project: project, store: store} do
      assert {:error, {:unsupported_content, :svg}} =
               Assets.store_upload(
                 project.id,
                 "logo.svg",
                 ~s(<svg xmlns="http://www.w3.org/2000/svg"/>),
                 scope: scope,
                 transport: store.transport
               )

      assert Assets.list_assets!(scope: scope) == []
      assert writes(store) == []
    end

    # `assets/FR-004/S1` and `S2` together: absent from the project's assets,
    # and still there to be found.
    @tag subject: "Lagrange.Assets/failed-put-leaves-row-reserved"
    test "a failed put leaves the row :reserved and out of the project's assets",
         %{scope: scope, project: project} do
      assert {:error, {:object_store_refused, 503}} =
               Assets.store_upload(project.id, "photo.png", @png,
                 scope: scope,
                 transport: fn _request -> {:ok, %{status: 503, headers: %{}, body: ""}} end
               )

      assert Assets.list_assets_for_project!(project.id, scope: scope) == []

      assert [%{state: :reserved, stored_at: nil, byte_size: nil}] =
               Assets.list_assets!(scope: scope)
    end

    @tag subject: "Lagrange.Assets/transport-reach-store-reports-raise"
    test "a transport that cannot reach the store reports it and does not raise",
         %{scope: scope, project: project} do
      assert {:error, {:object_transport_failed, :econnrefused}} =
               Assets.store_upload(project.id, "photo.png", @png,
                 scope: scope,
                 transport: fn _request -> {:error, :econnrefused} end
               )

      assert [%{state: :reserved}] = Assets.list_assets!(scope: scope)
    end
  end

  describe "remove_asset/2" do
    # `assets/FR-006/S1`
    @tag subject: "Lagrange.Assets/removes-object-record"
    test "removes the object and then the record", %{scope: scope, project: project, store: store} do
      {:ok, asset} =
        Assets.store_upload(project.id, "photo.png", @png,
          scope: scope,
          transport: store.transport
        )

      assert :ok = Assets.remove_asset(asset, scope: scope, transport: store.transport)

      assert Assets.list_assets!(scope: scope) == []
      assert fetch(store, asset.key) == :absent
    end

    # `assets/FR-006/S2`. The record surviving is the requirement, not a
    # consequence -- a removal that deleted the row first would pass every
    # assertion above and fail this one alone.
    @tag subject: "Lagrange.Assets/failed-object-removal-leaves-record"
    test "a failed object removal leaves the record and reports the failure",
         %{scope: scope, project: project, store: store} do
      {:ok, asset} =
        Assets.store_upload(project.id, "photo.png", @png,
          scope: scope,
          transport: store.transport
        )

      assert {:error, {:object_store_refused, 500}} =
               Assets.remove_asset(asset,
                 scope: scope,
                 transport: fn _request -> {:ok, %{status: 500, headers: %{}, body: ""}} end
               )

      assert [%{id: still_there}] = Assets.list_assets!(scope: scope)
      assert still_there == asset.id
      assert %{body: @png} = fetch(store, asset.key)
    end
  end

  # A store that keeps what it was given, so the round trip is asserted against
  # the bytes rather than against the fact that a put was issued.
  defp start_store do
    {:ok, pid} = Agent.start_link(fn -> %{objects: %{}, writes: []} end)

    transport = fn request -> handle(pid, request) end

    %{pid: pid, transport: transport}
  end

  defp handle(pid, %{method: :put, key: key, body: body, headers: headers}) do
    content_type =
      Enum.find_value(headers, fn {name, value} -> if name == "content-type", do: value end)

    Agent.update(pid, fn state ->
      %{
        state
        | objects: Map.put(state.objects, key, %{body: body, content_type: content_type}),
          writes: state.writes ++ [key]
      }
    end)

    {:ok, %{status: 200, headers: %{}, body: ""}}
  end

  defp handle(pid, %{method: :get, key: key}) do
    case Agent.get(pid, & &1.objects[key]) do
      nil ->
        {:ok, %{status: 404, headers: %{}, body: ""}}

      %{body: body, content_type: content_type} ->
        {:ok, %{status: 200, headers: %{"content-type" => [content_type]}, body: body}}
    end
  end

  defp handle(pid, %{method: :delete, key: key}) do
    Agent.update(pid, fn state -> %{state | objects: Map.delete(state.objects, key)} end)
    {:ok, %{status: 204, headers: %{}, body: ""}}
  end

  defp fetch(store, key) do
    case Objects.get(key, transport: store.transport) do
      {:ok, object} -> object
      {:error, :object_not_found} -> :absent
    end
  end

  defp writes(store), do: Agent.get(store.pid, & &1.writes)
end
