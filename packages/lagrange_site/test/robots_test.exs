defmodule LagrangeSite.RobotsTest do
  @moduledoc """
  What a site has asked not to be fetched from, and why that refusal is its own
  kind.
  """
  use ExUnit.Case, async: true
  # guards: unstated -- a path a site's robots rules forbid is refused as its own kind

  alias LagrangeSite.Robots

  @public {93, 184, 216, 34}

  test "the crawler's default name names no product" do
    assert Robots.agent() == "lagrange-reference"
  end

  defp serving(body, opts \\ []) do
    [
      destination: LagrangeSite.TestPolicy,
      resolver: fn _host -> {:ok, [@public]} end,
      transport: fn _request ->
        {:ok, %{status: Keyword.get(opts, :status, 200), headers: %{}, body: body}}
      end
    ]
  end

  describe "a site that forbids the path" do
    @tag subject: "LagrangeSite.Robots.allows?/2/refused-refusal-names-rule"
    test "🔒 is refused, and the refusal names the rule" do
      assert {:error, refusal} =
               Robots.allows?(
                 "https://reference.test/private/page",
                 serving("User-agent: *\nDisallow: /private")
               )

      assert refusal.kind == :robots_disallowed
      assert refusal.rule == "/private"
    end

    @tag subject: "LagrangeSite.Robots.allows?/2/refusal-distinguishable-from-address-refusal"
    test "🔒 and that refusal is distinguishable from an address refusal" do
      assert {:error, %{kind: :robots_disallowed}} =
               Robots.allows?("https://reference.test/x", serving("User-agent: *\nDisallow: /"))

      assert {:error, %{kind: :address_refused}} =
               Robots.allows?("https://reference.test/x",
                 destination: LagrangeSite.TestPolicy,
                 resolver: fn _ -> {:ok, [{10, 0, 0, 7}]} end,
                 transport: fn _ -> {:ok, %{status: 200, headers: %{}, body: ""}} end
               )

      # The two call for opposite responses: try the next candidate, versus the
      # search returned something pointed at our own network.
    end
  end

  describe "a body in UTF-8 or not" do
    @tag subject: "LagrangeSite.Robots.allows?/2/letter-holding-byte-0x85-not"
    test "a letter holding the byte 0x85 is not cut into a wider rule" do
      body = "User-agent: *\nDisallow: /\u{0445}\u{043B}\u{0435}\u{0431}"

      assert :ok =
               Robots.allows?("https://reference.test/\u{0445}\u{043E}\u{0440}", serving(body))

      assert {:error, %{rule: "/\u{0445}\u{043B}\u{0435}\u{0431}"}} =
               Robots.allows?(
                 "https://reference.test/\u{0445}\u{043B}\u{0435}\u{0431}/x",
                 serving(body)
               )
    end

    @tag subject: "LagrangeSite.Robots.allows?/2/invalid-byte-does-not-hide"
    test "an invalid byte does not hide the rule after it" do
      body = "# bad " <> <<0xFF>> <> "\nUser-agent: *\nDisallow: /private"

      assert {:error, %{rule: "/private"}} =
               Robots.allows?("https://reference.test/private/x", serving(body))
    end
  end

  describe "a site that permits it" do
    @tag subject: "LagrangeSite.Robots.allows?/2/unrelated-prohibition-does-not-apply"
    test "an unrelated prohibition does not apply" do
      assert :ok =
               Robots.allows?(
                 "https://reference.test/shop",
                 serving("User-agent: *\nDisallow: /private")
               )
    end

    @tag subject: "LagrangeSite.Robots.allows?/2/narrower-allow-beats-broader-disallow"
    test "a narrower Allow beats a broader Disallow" do
      assert :ok =
               Robots.allows?(
                 "https://reference.test/private/public-bit",
                 serving("User-agent: *\nDisallow: /private\nAllow: /private/public-bit")
               )
    end

    @tag subject: "LagrangeSite.Robots.allows?/2/empty-disallow-permits-everything-rather"
    test "🔒 an empty Disallow permits everything rather than forbidding it" do
      assert :ok = Robots.allows?("https://reference.test/x", serving("User-agent: *\nDisallow:"))
    end

    @tag subject: "LagrangeSite.Robots.allows?/2/rule-aimed-at-another-crawler"
    test "a rule aimed at another crawler is not ours" do
      assert :ok =
               Robots.allows?(
                 "https://reference.test/x",
                 serving("User-agent: some-other-bot\nDisallow: /")
               )
    end

    @tag subject: "LagrangeSite.Robots.allows?/2/rule-naming-this-platform-preferred"
    test "a rule naming this platform is preferred over the wildcard group" do
      body = """
      User-agent: *
      Disallow: /

      User-agent: #{Robots.agent()}
      Disallow: /admin
      """

      assert :ok = Robots.allows?("https://reference.test/shop", serving(body))

      assert {:error, %{kind: :robots_disallowed, rule: "/admin"}} =
               Robots.allows?("https://reference.test/admin", serving(body))
    end

    @tag subject: "LagrangeSite.Robots.allows?/2/comments-blank-lines-ignored"
    test "comments and blank lines are ignored" do
      assert {:error, %{kind: :robots_disallowed}} =
               Robots.allows?(
                 "https://reference.test/private",
                 serving("# a note\n\nUser-agent: *   # trailing\nDisallow: /private")
               )
    end
  end

  describe "a site with nothing to say" do
    @tag subject: "LagrangeSite.Robots.allows?/2/404-absence-rules-not-prohibition"
    test "a 404 is an absence of rules, not a prohibition" do
      assert :ok = Robots.allows?("https://reference.test/x", serving("", status: 404))
    end

    @tag subject: "LagrangeSite.Robots.allows?/2/empty-body-same"
    test "an empty body is the same" do
      assert :ok = Robots.allows?("https://reference.test/x", serving(""))
    end

    @tag subject: "LagrangeSite.Robots.allows?/2/but-robots-file-could-not"
    test "🔒 but a robots file that could not be fetched is not permission" do
      assert {:error, %{kind: :transport_failed}} =
               Robots.allows?("https://reference.test/x",
                 destination: LagrangeSite.TestPolicy,
                 resolver: fn _ -> {:ok, [@public]} end,
                 transport: fn _ -> {:error, :econnrefused} end
               )
    end
  end
end
