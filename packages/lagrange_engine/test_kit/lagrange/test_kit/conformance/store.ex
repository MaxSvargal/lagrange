if Mix.env() == :test do
  defmodule Lagrange.Engine.Store.Conformance do
    @moduledoc """
    The suite every `Lagrange.Engine.Store` adapter is held to
    (`verification/FR-037`). `opts:` names a public zero-arity function of the
    test module whose keyword list is passed to every `put/4` and `get/2`:

        use ExUnit.Case, async: true
        use Lagrange.Engine.Store.Conformance, adapter: MyStore, opts: :my_opts
    """
    @moduledoc tier: :internal

    defmacro __using__(opts) do
      quote bind_quoted: [opts: opts] do
        @adapter Keyword.fetch!(opts, :adapter)
        @store_opts Keyword.get(opts, :opts)

        setup do
          call_opts = if @store_opts, do: apply(__MODULE__, @store_opts, []), else: []
          tenant_id = Ecto.UUID.generate()
          %{opts: call_opts, tenant_id: tenant_id, run_id: Ecto.UUID.generate()}
        end

        describe "store conformance (#{inspect(@adapter)})" do
          @tag subject: "Lagrange.Engine.Store#behaviour/#{inspect(@adapter)}"
          test "declares the store behaviour" do
            behaviours = Keyword.get_values(@adapter.module_info(:attributes), :behaviour)
            assert Lagrange.Engine.Store in List.flatten(behaviours)
          end

          @tag subject: "Lagrange.Engine.Store#read_back/#{inspect(@adapter)}"
          test "reads back the bytes and type it was given", %{opts: opts, tenant_id: tenant_id} do
            key = @adapter.artifact_key(%{tenant_id: tenant_id, id: Ecto.UUID.generate()})
            body = <<0, 1, 2, 255>> <> "conformance"

            assert :ok = @adapter.put(key, body, "application/octet-stream", opts)

            assert {:ok, %{body: ^body, content_type: "application/octet-stream"}} =
                     @adapter.get(key, opts)
          end

          @tag subject: "Lagrange.Engine.Store#replace/#{inspect(@adapter)}"
          test "a later put replaces the earlier bytes", %{opts: opts, tenant_id: tenant_id} do
            key = @adapter.artifact_key(%{tenant_id: tenant_id, id: Ecto.UUID.generate()})

            assert :ok = @adapter.put(key, "first", "text/plain", opts)
            assert :ok = @adapter.put(key, "second", "text/plain", opts)
            assert {:ok, %{body: "second"}} = @adapter.get(key, opts)
          end

          @tag subject: "Lagrange.Engine.Store#empty/#{inspect(@adapter)}"
          test "an empty body is kept, not mistaken for an absent one",
               %{opts: opts, tenant_id: tenant_id} do
            key = @adapter.artifact_key(%{tenant_id: tenant_id, id: Ecto.UUID.generate()})

            assert :ok = @adapter.put(key, "", "text/plain", opts)
            assert {:ok, %{body: ""}} = @adapter.get(key, opts)
          end

          @tag subject: "Lagrange.Engine.Store#not_found/#{inspect(@adapter)}"
          test "a key never written is not found", %{opts: opts, tenant_id: tenant_id} do
            key = @adapter.artifact_key(%{tenant_id: tenant_id, id: Ecto.UUID.generate()})
            assert {:error, :object_not_found} = @adapter.get(key, opts)
          end

          @tag subject: "Lagrange.Engine.Store#stream/#{inspect(@adapter)}"
          test "a streamed put reads back whole, streamed and by size",
               %{opts: opts, tenant_id: tenant_id} do
            key = @adapter.artifact_key(%{tenant_id: tenant_id, id: Ecto.UUID.generate()})
            chunks = [<<0, 1, 2>>, "", "streamed", <<255>>]
            body = IO.iodata_to_binary(chunks)

            assert :ok = @adapter.put_stream(key, Stream.map(chunks, & &1), "text/plain", opts)
            assert {:ok, %{body: ^body}} = @adapter.get(key, opts)
            assert {:ok, ^body} = @adapter.stream_to(key, "", opts)
            assert {:ok, %{byte_size: size}} = @adapter.head(key, opts)
            assert size == byte_size(body)
          end

          @tag subject: "Lagrange.Engine.Store#stream_absent/#{inspect(@adapter)}"
          test "an absent key is not found streamed or by size",
               %{opts: opts, tenant_id: tenant_id} do
            key = @adapter.artifact_key(%{tenant_id: tenant_id, id: Ecto.UUID.generate()})
            assert {:error, :object_not_found} = @adapter.stream_to(key, "", opts)
            assert {:error, :object_not_found} = @adapter.head(key, opts)
          end

          @tag subject: "Lagrange.Engine.Store#keys/#{inspect(@adapter)}"
          test "keys carry the tenant and differ per tenant, run and call",
               %{tenant_id: tenant_id, run_id: run_id} do
            other_tenant = Ecto.UUID.generate()
            artifact = Ecto.UUID.generate()

            artifact_key = @adapter.artifact_key(%{tenant_id: tenant_id, id: artifact})
            assert artifact_key =~ to_string(tenant_id)
            refute artifact_key == @adapter.artifact_key(%{tenant_id: other_tenant, id: artifact})

            assert {:ok, first} = @adapter.transcript_key(tenant_id, run_id, "toolu_1")
            assert {:ok, second} = @adapter.transcript_key(tenant_id, run_id, "toolu_2")
            assert {:ok, archive} = @adapter.run_archive_key(tenant_id, run_id)
            assert {:ok, elsewhere} = @adapter.run_archive_key(other_tenant, run_id)

            keys = [artifact_key, first, second, archive, elsewhere]
            assert Enum.all?(keys, &is_binary/1)
            assert length(Enum.uniq(keys)) == length(keys)
            assert Enum.all?([first, second, archive], &(&1 =~ to_string(tenant_id)))
          end

          @tag subject: "Lagrange.Engine.Store#tenant_isolation/#{inspect(@adapter)}"
          test "blobs under one tenant's key are not read under another's",
               %{opts: opts, tenant_id: tenant_id} do
            artifact = Ecto.UUID.generate()
            key = @adapter.artifact_key(%{tenant_id: tenant_id, id: artifact})
            stranger = @adapter.artifact_key(%{tenant_id: Ecto.UUID.generate(), id: artifact})

            assert :ok = @adapter.put(key, "mine", "text/plain", opts)
            assert {:error, :object_not_found} = @adapter.get(stranger, opts)
          end
        end
      end
    end
  end
end
