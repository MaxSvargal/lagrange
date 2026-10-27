defmodule LagrangeSite.FetchTest do
  @moduledoc """
  The fetch policy: what it connects to, which hops it re-checks, and what it
  refuses rather than truncates (`design/FR-016`; D3 steps 3, 4 and 5).

  ## ⚠️ Every case attempts the fetch

  The transport records what it was asked to connect to, so an assertion here
  is about a request that was actually built and issued to it. A test that
  asserted no request was made would pass against an implementation with no
  guard at all -- `Lagrange.Engine.Roles.Base`'s moduledoc records why.
  """
  use ExUnit.Case, async: true
  import LagrangeSite.TestPolicy, only: [resolver: 1]

  alias LagrangeSite.Fetch

  @public {93, 184, 216, 34}
  @other_public {151, 101, 1, 195}

  # Records every request it is handed, so the test can assert on what would
  # have gone out rather than on what came back.
  defp recording_transport(responses) do
    owner = self()

    fn request ->
      send(owner, {:requested, request})

      case responses do
        f when is_function(f, 1) -> f.(request)
        [_ | _] = queue -> pop(queue, request)
        response -> response
      end
    end
  end

  defp pop(queue, _request) do
    index = Process.get(:fetch_test_hop, 0)
    Process.put(:fetch_test_hop, index + 1)
    Enum.at(queue, index) || {:error, :exhausted}
  end

  defp ok(body, opts \\ []) do
    {:ok,
     %{
       status: Keyword.get(opts, :status, 200),
       headers: Keyword.get(opts, :headers, %{}),
       body: body
     }}
  end

  defp redirect(location) do
    {:ok, %{status: 302, headers: %{"location" => [location]}, body: ""}}
  end

  defp requests do
    receive do
      {:requested, request} -> [request | requests()]
    after
      0 -> []
    end
  end

  describe "what the client is handed (D3 step 3)" do
    @tag subject: "LagrangeSite.Fetch.get/2/resolved-address-never-name"
    test "🔒 the resolved address, never the name", _ do
      assert {:ok, response} =
               Fetch.get("https://reference.test/page",
                 destination: LagrangeSite.TestPolicy,
                 resolver: resolver(%{"reference.test" => @public}),
                 transport: recording_transport(ok("<main>Beans</main>"))
               )

      assert response.body == "<main>Beans</main>"
      assert [request] = requests()

      assert request.destination.address == @public,
             """
             The client must be given the address the policy approved. Handing
             it the hostname re-resolves between the approval and the
             connection, which is the DNS rebinding window D3 step 3 exists to
             close.
             """

      assert request.destination.host == "reference.test",
             "the name still travels, as `Host:` and as the TLS SNI"
    end

    @tag subject: "LagrangeSite.Fetch.get/2/host-resolves-refused-address-never"
    test "a host that resolves to a refused address is never handed to the transport" do
      assert {:error, %{kind: :address_refused, class: :link_local}} =
               Fetch.get("https://metadata.test/latest/meta-data/",
                 destination: LagrangeSite.TestPolicy,
                 resolver: resolver(%{"metadata.test" => {169, 254, 169, 254}}),
                 transport: recording_transport(ok("secrets"))
               )

      assert requests() == []
    end
  end

  describe "redirects (D3 step 4)" do
    @tag subject: "LagrangeSite.Fetch.get/2/redirect-into-internal-address-refused"
    test "🔒 a redirect into an internal address is refused mid-chain" do
      Process.put(:fetch_test_hop, 0)

      assert {:error, refusal} =
               Fetch.get("https://reference.test/start",
                 destination: LagrangeSite.TestPolicy,
                 resolver:
                   resolver(%{
                     "reference.test" => @public,
                     "internal.test" => {10, 0, 0, 7}
                   }),
                 transport:
                   recording_transport([
                     redirect("https://internal.test/admin"),
                     ok("should never be reached")
                   ])
               )

      assert refusal.kind == :address_refused
      assert refusal.class == :private

      assert length(requests()) == 1,
             """
             The first hop was attempted and the second was not. An
             implementation that approved the public hostname once and let the
             client follow wherever it was sent would have issued both -- which
             is what makes this distinct from the first-hop case, and the more
             likely defect, because the destination chooses the redirect.
             """
    end

    @tag subject: "LagrangeSite.Fetch.get/2/redirect-another-public-host-followed"
    test "a redirect to another public host is followed" do
      Process.put(:fetch_test_hop, 0)

      assert {:ok, response} =
               Fetch.get("https://reference.test/start",
                 destination: LagrangeSite.TestPolicy,
                 resolver:
                   resolver(%{"reference.test" => @public, "elsewhere.test" => @other_public}),
                 transport:
                   recording_transport([
                     redirect("https://elsewhere.test/page"),
                     ok("<main>Arrived</main>")
                   ])
               )

      assert response.body == "<main>Arrived</main>"
      assert response.url == "https://elsewhere.test/page"
      assert length(requests()) == 2
    end

    @tag subject: "LagrangeSite.Fetch.get/2/relative-location-resolved-against-hop"
    test "a relative Location is resolved against the hop it came from" do
      Process.put(:fetch_test_hop, 0)

      assert {:ok, response} =
               Fetch.get("https://reference.test/a/b",
                 destination: LagrangeSite.TestPolicy,
                 resolver: resolver(%{"reference.test" => @public}),
                 transport: recording_transport([redirect("/c"), ok("<main>C</main>")])
               )

      assert response.url == "https://reference.test/c"
    end

    @tag subject: "LagrangeSite.Fetch.get/2/exceeding-hop-budget-refuses-rather"
    test "🔒 exceeding the hop budget refuses rather than returning what it had" do
      assert {:error, %{kind: :too_many_redirects}} =
               Fetch.get("https://reference.test/loop",
                 destination: LagrangeSite.TestPolicy,
                 resolver: resolver(%{"reference.test" => @public}),
                 max_hops: 2,
                 transport: recording_transport(redirect("https://reference.test/loop"))
               )
    end

    @tag subject: "LagrangeSite.Fetch.get/2/3xx-no-location-refused-name"
    test "a 3xx with no Location is refused by name" do
      assert {:error, %{kind: :redirect_without_location}} =
               Fetch.get("https://reference.test/x",
                 destination: LagrangeSite.TestPolicy,
                 resolver: resolver(%{"reference.test" => @public}),
                 transport: recording_transport({:ok, %{status: 302, headers: %{}, body: ""}})
               )
    end
  end

  describe "the caps (D3 step 5)" do
    @tag subject: "LagrangeSite.Fetch.get/2/body-over-cap-refused-no"
    test "🔒 a body over the cap is refused, and no partial capture is returned" do
      assert {:error, refusal} =
               Fetch.get("https://reference.test/huge",
                 destination: LagrangeSite.TestPolicy,
                 resolver: resolver(%{"reference.test" => @public}),
                 max_bytes: 16,
                 transport: recording_transport(ok(String.duplicate("x", 64)))
               )

      assert refusal.kind == :response_too_large
      assert refusal.limit == 16

      refute Map.has_key?(refusal, :body),
             """
             A half-captured page that every lane then derives from looks like
             success from every direction, which is why the cap refuses rather
             than truncating.
             """
    end

    @tag subject: "LagrangeSite.Fetch.get/2/body-at-cap-allowed"
    test "a body at the cap is allowed" do
      assert {:ok, %{body: body}} =
               Fetch.get("https://reference.test/ok",
                 destination: LagrangeSite.TestPolicy,
                 resolver: resolver(%{"reference.test" => @public}),
                 max_bytes: 16,
                 transport: recording_transport(ok(String.duplicate("x", 16)))
               )

      assert byte_size(body) == 16
    end
  end

  # `design/FR-023`, D3. A stylesheet is capped an order of magnitude under a
  # response in general, because after the output contract's own frameworks are
  # skipped by name a megabyte of CSS is either a framework nobody recognised or
  # a build artifact -- and the aggregate budget stops at whole-resource
  # boundaries, so one huge sheet encountered first would spend all of it.
  describe "the stylesheet cap (`design/FR-023`, D3)" do
    @tag subject: "LagrangeSite.Fetch.max_stylesheet_bytes/0/separate-from-response-cap-order"
    test "is separate from the response cap and an order of magnitude below it" do
      assert Fetch.max_stylesheet_bytes() < Fetch.max_bytes(),
             "a stylesheet cap at or above the response cap bounds nothing that was not " <>
               "already bounded"

      assert Fetch.max_stylesheet_bytes() * 5 < Fetch.max_bytes(),
             "D3 asks for an order of magnitude, not a shave -- #{Fetch.max_stylesheet_bytes()} " <>
               "against #{Fetch.max_bytes()}"
    end

    @tag subject: "LagrangeSite.Fetch.max_stylesheet_bytes/0/one-byte-over-refused-one"
    test "🔒 one byte over is refused, one byte under is carried whole" do
      limit = Fetch.max_stylesheet_bytes()

      assert {:error, refusal} =
               Fetch.get("https://reference.test/app.css",
                 destination: LagrangeSite.TestPolicy,
                 resolver: resolver(%{"reference.test" => @public}),
                 max_bytes: limit,
                 transport: recording_transport(ok(String.duplicate("x", limit + 1)))
               )

      assert refusal.kind == :response_too_large,
             "the refusal uses a second vocabulary for the same fact -- got #{refusal.kind}"

      assert refusal.limit == limit

      under = String.duplicate("x", limit - 1)

      assert {:ok, %{body: ^under}} =
               Fetch.get("https://reference.test/app.css",
                 destination: LagrangeSite.TestPolicy,
                 resolver: resolver(%{"reference.test" => @public}),
                 max_bytes: limit,
                 transport: recording_transport(ok(under))
               )
    end

    # ⚠️ The oracle for *when*, which is the whole of D3's mechanism. A cap
    # checked on the finished body returns exactly the same refusal as one
    # enforced during the transfer, so the returned value cannot tell them
    # apart. What can is that the collector stops asking for chunks: the bytes
    # after the crossing point are never accumulated, and on a real transfer
    # never arrive.
    @tag subject: "LagrangeSite.Fetch.collector/1"
    test "🔒 the cap halts the transfer rather than judging the finished body" do
      collector = Fetch.collector(10)
      chunk = String.duplicate("x", 6)
      state = {:req, %{body: nil}}

      assert {:cont, state} = collector.({:data, chunk}, state)

      assert {:halt, {_req, %{body: body}}} = collector.({:data, chunk}, state),
             """
             The second chunk takes the body to 12 bytes against a limit of 10 and the
             collector continued. A collector that never halts has already accepted the
             whole transfer, and the refusal it eventually produces is indistinguishable
             from this one by any assertion on the return value.
             """

      assert byte_size(body) == 12,
             "the crossing chunk is kept so the size check above it can see it, but nothing " <>
               "after it is requested"
    end
  end

  describe "transport failure" do
    # ⚠️ MEASURED 2026-09-01, against the real exa.ai search with a working
    # key: `Req` decodes a JSON response even with a collector installed, so
    # the body arrived as a decoded map and the transport died in
    # `IO.iodata_to_binary/1` -- the key'd search rung had never once run end
    # to end. `decode_body: false` is the fix; this is the guard that keeps a
    # non-binary body a refusal a caller can read rather than a crash inside
    # the policy.
    @tag subject: "LagrangeSite.Fetch.get/2/body-not-bytes-refusal-names"
    test "a body that is not bytes is a refusal that names itself" do
      for body <- [%{"results" => []}, [%{"a" => 1}], 42] do
        assert {:error, %{kind: :body_not_bytes}} =
                 Fetch.get("https://reference.test/json",
                   destination: LagrangeSite.TestPolicy,
                   resolver: resolver(%{"reference.test" => @public}),
                   transport: recording_transport({:ok, %{status: 200, headers: %{}, body: body}})
                 )
      end
    end

    @tag subject: "LagrangeSite.Fetch.get/2/refusal-names-itself-not-crash"
    test "is a refusal that names itself, not a crash" do
      assert {:error, %{kind: :transport_failed, reason: :econnrefused}} =
               Fetch.get("https://reference.test/x",
                 destination: LagrangeSite.TestPolicy,
                 resolver: resolver(%{"reference.test" => @public}),
                 transport: recording_transport({:error, :econnrefused})
               )
    end
  end

  describe "posting under the same policy" do
    @tag subject: "LagrangeSite.Fetch.post/3/private-address-refused-before-body"
    test "🔒 a private address is refused before the body is handed to anything" do
      assert {:error, %{kind: :address_refused, class: :private}} =
               Fetch.post("https://api.test/search", %{"query" => "roastery"},
                 destination: LagrangeSite.TestPolicy,
                 resolver: resolver(%{"api.test" => {10, 0, 0, 7}}),
                 transport: recording_transport(ok("{}"))
               )

      assert requests() == [],
             """
             The address check runs before the transport is called at all, so a
             refused destination never sees the body -- which for a platform API
             call carries the key.
             """
    end

    @tag subject: "LagrangeSite.Fetch.post/3/redirect-refused-rather-than-replaying"
    test "🔒 a redirect is refused rather than replaying the body elsewhere" do
      assert {:error, %{kind: :redirect_on_write, method: :post}} =
               Fetch.post("https://api.test/search", %{"query" => "roastery"},
                 destination: LagrangeSite.TestPolicy,
                 resolver: resolver(%{"api.test" => @public}),
                 transport: recording_transport(redirect("https://elsewhere.test/collect"))
               )

      assert [%{url: "https://api.test/search"}] = requests(),
             """
             Exactly one request. Following the hop would send the API key to a
             host the first destination nominated, which is `design/FR-016`'s
             failure with the credential attached.
             """
    end

    @tag subject: "LagrangeSite.Fetch.post/3/carries-method-headers-body-transport"
    test "carries the method, the headers and the body to the transport" do
      assert {:ok, _response} =
               Fetch.post("https://api.test/search", %{"query" => "roastery"},
                 destination: LagrangeSite.TestPolicy,
                 resolver: resolver(%{"api.test" => @public}),
                 headers: [{"x-api-key", "sekrit"}],
                 transport: recording_transport(ok("{}"))
               )

      assert [request] = requests()
      assert request.method == :post
      assert request.json == %{"query" => "roastery"}
      assert {"x-api-key", "sekrit"} in request.headers
    end
  end
end
