defmodule Axonn.Storage.ObjectsTest do
  @moduledoc """
  The object adapter's refusal paths.

  Every test here injects a transport. That is not a convenience: the point of
  `assets/FR-005` is that the platform *attempts* the store and is refused, and
  a suite that could only observe that nothing was requested would grade
  nothing at all — `Axonn.Engine.Roles.Base`'s moduledoc records the argument.
  The real store is exercised by `assets/store-project-assets/S5`, which is
  tagged for the container.

  ⚠️ Key derivation is graded by `Axonn.Assets.StorageKeyIsDerivedAndConfinedTest`,
  the contract scenario, and not here.
  """
  # ⚠️ `async: false` is forced: two tests grade the unconfigured refusal, a
  # property of the APPLICATION ENVIRONMENT, and blanking it under `async: true`
  # fails the other tests running against the same global.
  use ExUnit.Case, async: false

  alias Axonn.Storage.Objects

  # ⚠️ Restores the PRIOR value rather than deleting the key. `delete_env`
  # discards what `config/test.exs` set, so the first test to run it leaves
  # every later test in the whole suite unconfigured.
  defp with_configuration(replacement, fun) do
    previous = Application.get_env(:axonn, Objects)
    Application.put_env(:axonn, Objects, replacement)

    try do
      fun.()
    after
      Application.put_env(:axonn, Objects, previous)
    end
  end

  @key "018f2c1a-6d3e-7a4b-9c8d-0e1f2a3b4c5d/assets/018f2c1a-6d3e-7a4b-9c8d-0e1f2a3b4c60"

  # Answers whatever it is told to, and records what it was asked. Deliberately
  # not a mock library: what these tests need is the request map, and a struct
  # in a closure is less machinery than a framework.
  defp transport(response) do
    parent = self()

    fn request ->
      send(parent, {:requested, request})
      response
    end
  end

  describe "transcript_key" do
    @tag subject: "Axonn.Storage.Objects/places-call-s-result-under"
    test "places a call's result under its tenant, run and tool_use_id" do
      assert Objects.transcript_key("t-1", "r-1", "toolu_1") ==
               {:ok, "t-1/transcripts/r-1/toolu_1"}
    end

    @tag subject: "Axonn.Storage.Objects/refuses-tool-use-id-leaves"
    test "refuses a tool_use_id that leaves its directory" do
      assert Objects.transcript_key("t-1", "r-1", "../toolu_1") ==
               {:error, {:unsafe_object_segment, :tool_use_id}}
    end

    @tag subject: "Axonn.Storage.Objects/refuses-empty-run-id"
    test "refuses an empty run id" do
      assert Objects.transcript_key("t-1", "", "toolu_1") ==
               {:error, {:unsafe_object_segment, :run_id}}
    end
  end

  describe "configuration" do
    @tag subject: "Axonn.Storage.Objects/names-absent-keys-never-their"
    test "names the absent keys and never their values" do
      # ⚠️ The values here are credential-shaped on purpose. If a future
      # version echoed configuration into the refusal, this is what would leak.
      configuration = [
        endpoint: nil,
        bucket: "",
        region: "us-east-1",
        access_key_id: "AKIA-SECRET-MARKER",
        secret_access_key: "  "
      ]

      with_configuration(configuration, fn ->
        assert {:error, {:object_store_not_configured, missing}} = Objects.configuration()

        # Blank and whitespace-only count as absent. A store configured with an
        # empty bucket is not configured; treating `""` as a value produces a
        # request to `s3:///key`, which fails somewhere far less legible.
        assert Enum.sort(missing) == [:bucket, :endpoint, :secret_access_key]
        refute inspect(missing) =~ "SECRET-MARKER"
      end)
    end

    @tag subject: "Axonn.Storage.Objects/what-every-operation-refuses-before"
    test "is what every operation refuses on, before it reaches a transport" do
      never = fn _request -> flunk("reached the transport with no configuration") end

      with_configuration([], fn ->
        assert {:error, {:object_store_not_configured, _}} =
                 Objects.put(@key, "bytes", "text/plain", transport: never)

        assert {:error, {:object_store_not_configured, _}} = Objects.get(@key, transport: never)

        assert {:error, {:object_store_not_configured, _}} =
                 Objects.delete(@key, transport: never)
      end)
    end
  end

  describe "the byte cap" do
    @tag subject: "Axonn.Storage.Objects/refuses-write-over-rather-than"
    test "refuses a write over it rather than truncating" do
      never = fn _request -> flunk("attempted a write over the cap") end

      over = :binary.copy("x", 11)

      assert {:error, {:object_too_large, 10}} =
               Objects.put(@key, over, "text/plain", max_bytes: 10, transport: never)
    end

    @tag subject: "Axonn.Storage.Objects/refuses-read-over-rather-than"
    test "refuses a read over it rather than returning the prefix" do
      body = :binary.copy("x", 11)

      assert {:error, {:object_too_large, 10}} =
               Objects.get(@key,
                 max_bytes: 10,
                 transport: transport({:ok, %{status: 200, headers: %{}, body: body}})
               )
    end

    @tag subject: "Axonn.Storage.Objects/module-s-own-number-default"
    test "is the module's own number by default" do
      assert Objects.max_bytes() == 25_000_000
    end
  end

  describe "put" do
    @tag subject: "Axonn.Storage.Objects/sends-bytes-content-type-under"
    test "sends the bytes and the content type under the given key" do
      assert :ok =
               Objects.put(@key, "PNGBYTES", "image/png",
                 transport: transport({:ok, %{status: 200, headers: %{}, body: ""}})
               )

      assert_received {:requested, request}
      assert request.method == :put
      assert request.key == @key
      assert request.body == "PNGBYTES"
      assert {"content-type", "image/png"} in request.headers
    end

    @tag subject: "Axonn.Storage.Objects/refuses-non-success-status-carrying"
    test "refuses on a non-success status, carrying the status and not the key" do
      assert {:error, {:object_store_refused, 403}} =
               Objects.put(@key, "bytes", "text/plain",
                 transport: transport({:ok, %{status: 403, headers: %{}, body: "<Error>..."}})
               )
    end

    @tag subject: "Axonn.Storage.Objects/refuses-transport-failure-naming-transport"
    test "refuses on a transport failure, naming it as transport" do
      assert {:error, {:object_transport_failed, %{reason: :econnrefused}}} =
               Objects.put(@key, "bytes", "text/plain",
                 transport: transport({:error, %{reason: :econnrefused}})
               )
    end
  end

  describe "get" do
    @tag subject: "Axonn.Storage.Objects/returns-bytes-store-s-content"
    test "returns the bytes and the store's content type" do
      assert {:ok, %{body: "PNGBYTES", content_type: "image/png"}} =
               Objects.get(@key,
                 transport:
                   transport(
                     {:ok,
                      %{
                        status: 200,
                        headers: %{"content-type" => ["image/png"]},
                        body: "PNGBYTES"
                      }}
                   )
               )
    end

    @tag subject: "Axonn.Storage.Objects/distinguishes-absent-object-empty-one"
    test "distinguishes an absent object from an empty one" do
      # ⚠️ The whole reason `:object_not_found` is its own answer. A record may
      # legitimately describe a zero-length file, so "no bytes" and "zero bytes"
      # cannot be the same result.
      assert {:error, :object_not_found} =
               Objects.get(@key,
                 transport: transport({:ok, %{status: 404, headers: %{}, body: ""}})
               )

      assert {:ok, %{body: ""}} =
               Objects.get(@key,
                 transport: transport({:ok, %{status: 200, headers: %{}, body: ""}})
               )
    end

    @tag subject: "Axonn.Storage.Objects/refuses-body-not-bytes-rather"
    test "refuses a body that is not bytes rather than coercing it" do
      assert {:error, {:object_body_not_bytes, :map}} =
               Objects.get(@key,
                 transport:
                   transport({:ok, %{status: 200, headers: %{}, body: %{"decoded" => true}}})
               )
    end
  end

  describe "delete" do
    @tag subject: "Axonn.Storage.Objects/issues-delete-key"
    test "issues a delete for the key" do
      assert :ok =
               Objects.delete(@key,
                 transport: transport({:ok, %{status: 204, headers: %{}, body: ""}})
               )

      assert_received {:requested, %{method: :delete, key: @key}}
    end

    @tag subject: "Axonn.Storage.Objects/treats-already-absent-object-done"
    test "treats an already-absent object as done, so a retry can complete" do
      # ⚠️ `assets/FR-006` deletes the record LAST, so a crash between the two
      # halves is retried against a key that is already gone. A refusal here
      # would make that retry permanently impossible.
      assert :ok =
               Objects.delete(@key,
                 transport: transport({:ok, %{status: 404, headers: %{}, body: ""}})
               )
    end

    @tag subject: "Axonn.Storage.Objects/refuses-any-other-failure-so"
    test "refuses on any other failure so the record is kept" do
      assert {:error, {:object_store_refused, 500}} =
               Objects.delete(@key,
                 transport: transport({:ok, %{status: 500, headers: %{}, body: ""}})
               )
    end
  end
end
