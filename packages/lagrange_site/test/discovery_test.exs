defmodule LagrangeSite.DiscoveryTest do
  @moduledoc """
  What goes out on the wire when a reference is searched for.

  ## ⚠️ Assertions are on the request, never on the arguments

  The transport records what it was handed, so "the business name is not in the
  search" is a claim about the bytes that would have left the host. A test that
  asserted `Discovery.search/2` was *called* with only a category would pass
  against an implementation that then read the brief out of anywhere else --
  which is the whole failure D4 rejects instruction-based prevention for.
  """
  use ExUnit.Case, async: true
  import LagrangeSite.TestPolicy, only: [resolver: 1]

  alias LagrangeSite.Discovery

  @public {93, 184, 216, 34}
  @business "Bean There Roasting Co"
  @domain "beanthere.example"

  defp transport(response) do
    owner = self()

    fn request ->
      send(owner, {:requested, request})
      response
    end
  end

  defp results(urls) do
    body = Jason.encode!(%{"results" => Enum.map(urls, &%{"url" => &1, "title" => "A page"})})
    {:ok, %{status: 200, headers: %{}, body: body}}
  end

  defp opts(response, extra \\ []) do
    Keyword.merge(
      [
        api_key: "sekrit",
        base_url: "https://api.exa.test",
        destination: LagrangeSite.TestPolicy,
        resolver: resolver(%{"api.exa.test" => @public}),
        transport: transport(response)
      ],
      extra
    )
  end

  defp request do
    receive do
      {:requested, request} -> request
    after
      0 -> flunk("no request was issued")
    end
  end

  describe "what the search carries (design/FR-014, D4)" do
    @tag subject: "LagrangeSite.Discovery.search/2/category-neither-business-name-nor"
    test "🔒 the category, and neither the business name nor its domain" do
      assert {:ok, _candidates} =
               Discovery.search(
                 "independent coffee roastery",
                 opts(results(["https://roasters.example/"]))
               )

      sent = request()
      body = Jason.encode!(sent.json)

      assert body =~ "independent coffee roastery"

      refute body =~ @business,
             """
             `design/FR-014`/S1. A search on the customer's own name returns the
             customer's own site, the capture succeeds, and the design is
             derived from the thing being replaced. Every downstream check
             passes.
             """

      refute body =~ @domain
    end

    @tag subject: "LagrangeSite.Discovery.search/2/query-built-from-category-alone"
    test "the query is built from the category alone" do
      assert {:ok, _candidates} =
               Discovery.search(
                 "independent coffee roastery",
                 opts(results(["https://roasters.example/"]))
               )

      assert request().json["query"] == Discovery.query("independent coffee roastery")
    end

    @tag subject: "LagrangeSite.Discovery.search/2/key-travels-header-rather-than"
    test "the key travels as a header rather than in the query" do
      assert {:ok, _candidates} =
               Discovery.search("roastery", opts(results(["https://roasters.example/"])))

      sent = request()

      assert {"x-api-key", "sekrit"} in sent.headers
      refute Jason.encode!(sent.json) =~ "sekrit"
      refute sent.url =~ "sekrit"
    end

    @tag subject: "LagrangeSite.Discovery.search/2/post-through-fetch-policy-not"
    test "it is a POST through the fetch policy, not a bare client call" do
      assert {:ok, _candidates} =
               Discovery.search("roastery", opts(results(["https://roasters.example/"])))

      sent = request()

      assert sent.method == :post

      assert sent.destination.address == @public,
             """
             A destination that came back from `Address.resolve/2` is the proof
             the call went through the policy. A client given the hostname
             directly would carry no resolved address at all.
             """
    end
  end

  describe "candidates" do
    @tag subject: "LagrangeSite.Discovery.search/2/come-back-order-search-returned"
    test "come back in the order the search returned them" do
      assert {:ok, candidates} =
               Discovery.search(
                 "roastery",
                 opts(results(["https://one.example/", "https://two.example/"]))
               )

      assert Enum.map(candidates, & &1.url) == ["https://one.example/", "https://two.example/"]
      assert {:ok, %{url: "https://one.example/"}} = Discovery.choose(candidates, "roastery")
    end

    @tag subject: "LagrangeSite.Discovery.search/2/one-request-asking-fifteen-results"
    test "one request, asking for fifteen results" do
      assert {:ok, _candidates} =
               Discovery.search("roastery", opts(results(["https://one.example/"])))

      assert request().json["numResults"] == 15
      assert requests() == [], "the search issued more than one request"
    end

    @tag subject: "LagrangeSite.Discovery.search/2/each-keeps-image-search-returned"
    test "each keeps the image the search returned, or nil" do
      body =
        Jason.encode!(%{
          "results" => [
            %{"url" => "https://one.example/", "image" => "https://cdn.example/one.png"},
            %{"url" => "https://two.example/"}
          ]
        })

      assert {:ok,
              [
                %{url: "https://one.example/", image: "https://cdn.example/one.png"},
                %{url: "https://two.example/", image: nil}
              ]} =
               Discovery.search("roastery", opts({:ok, %{status: 200, headers: %{}, body: body}}))
    end

    @tag subject: "LagrangeSite.Discovery.search/2/result-no-url-dropped-rather"
    test "a result with no url is dropped rather than becoming a broken candidate" do
      body =
        Jason.encode!(%{"results" => [%{"title" => "No url"}, %{"url" => "https://ok.test/"}]})

      assert {:ok, [%{url: "https://ok.test/"}]} =
               Discovery.search("roastery", opts({:ok, %{status: 200, headers: %{}, body: body}}))
    end
  end

  describe "what it refuses (design/FR-018)" do
    @tag subject: "LagrangeSite.Discovery.search/2/empty-result-set-naming-category"
    test "an empty result set, naming the category that found nothing" do
      assert {:error, %{kind: :no_candidates, category: "roastery"}} =
               Discovery.search("roastery", opts(results([])))
    end

    @tag subject: "LagrangeSite.Discovery.search/2/missing-key-own-name-rather"
    test "🔒 a missing key, by its own name rather than as a failed search" do
      assert {:error, %{kind: :search_unconfigured}} =
               Discovery.search("roastery", opts(results([]), api_key: nil))

      assert_received_nothing()
    end

    @tag subject: "LagrangeSite.Discovery.search/2/non-2xx-answer-which-not"
    test "a non-2xx answer, which is not the same as finding nothing" do
      assert {:error, %{kind: :search_unreadable, status: 429}} =
               Discovery.search(
                 "roastery",
                 opts({:ok, %{status: 429, headers: %{}, body: "slow down"}})
               )
    end

    @tag subject: "LagrangeSite.Discovery.search/2/body-not-agreed-shape-rather"
    test "a body that is not the agreed shape, rather than reading it as empty" do
      assert {:error, %{kind: :search_unreadable}} =
               Discovery.search(
                 "roastery",
                 opts({:ok, %{status: 200, headers: %{}, body: "<html>nope</html>"}})
               )
    end

    @tag subject: "LagrangeSite.Discovery.search/2/fetch-policys-own-refusal-reaches"
    test "and the fetch policy's own refusal reaches the caller intact" do
      assert {:error, %{kind: :address_refused, class: :private}} =
               Discovery.search(
                 "roastery",
                 opts(results([]),
                   destination: LagrangeSite.TestPolicy,
                   resolver: resolver(%{"api.exa.test" => {10, 0, 0, 7}})
                 )
               )
    end
  end

  defp requests(acc \\ []) do
    receive do
      {:requested, request} -> requests([request | acc])
    after
      0 -> Enum.reverse(acc)
    end
  end

  defp assert_received_nothing do
    receive do
      {:requested, request} ->
        flunk("""
        A request went out with no key configured: #{inspect(request.url)}.
        It would come back 401 and read as a search that found nothing, which
        is `design/FR-018`'s other reason and calls for a different response.
        """)
    after
      0 -> :ok
    end
  end
end
