defmodule LagrangeGen.TemplatesTest do
  @moduledoc "A generator's template is a checked file, and its output a recorded one (`platform/FR-098`)."
  use ExUnit.Case, async: true

  @moduletag closure: :tree

  alias Gatehouse.Tests.Golden
  alias LagrangeGen.{Accounts, Base, Plan, Subscriptions}

  @app "shop_floor"
  @fields [%{"name" => "title", "type" => "string", "required" => true}]
  @templates Path.expand("../../../*/priv/{templates,base}/**/*", __DIR__)
  @assigns [
    app: @app,
    otp: "ShopFloor",
    web: "ShopFloorWeb",
    live?: true,
    port: 4000,
    operations?: false,
    routes: "",
    paths: ~s(["/"]),
    html_attrs: "",
    body_attrs: "",
    viewport: "",
    head: "",
    title: ~s("Home"),
    body_end: "",
    dev_config: ""
  ]

  defp golden(name, files), do: Golden.check(name, files, Path.expand("../golden", __DIR__))

  defp source(path) do
    if Path.extname(path) == ".eex",
      do: EEx.eval_file(path, assigns: @assigns),
      else: File.read!(path)
  end

  defp elixir?(path), do: Path.extname(String.replace_suffix(path, ".eex", "")) in ~w(.ex .exs)

  defp unparsed(paths) do
    for path <- paths,
        File.regular?(path),
        elixir?(path),
        match?({:error, _reason}, Code.string_to_quoted(source(path), file: path)),
        do: path
  end

  defp plan(items, scope) do
    Plan.new(%{
      "items" => items,
      "entities" => [%{"name" => "Deal", "scope" => scope, "fields" => @fields}],
      "operations" => [%{"slug" => "delete_deal", "entity" => "Deal", "kind" => "delete"}],
      "plans" => [%{"name" => "free"}, %{"name" => "pro", "price" => 900}]
    })
  end

  defp wired(items, scope) do
    plan = plan(items, scope)
    Accounts.wire(Base.files(@app, "live"), @app, plan)
  end

  defp billed(items, scope) do
    plan = plan(items, scope)
    Subscriptions.wire(Accounts.wire(Base.files(@app, "live"), @app, plan), @app, plan)
  end

  @tag scenario: "platform/FR-098/S2"

  @tag subject: "platform/FR-098/S2/every-template-parses"
  test "every template parses" do
    assert unparsed(Path.wildcard(@templates, match_dot: true)) == []
  end

  @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @tag scenario: "platform/FR-098/S2"
  @tag subject: "platform/FR-098/S2/a-template-that-does-not-parse-is-named"
  test "a template that does not parse is named, rendered first when it is eex", %{tmp_dir: dir} do
    paths =
      for {name, source} <- [
            {"parses.ex", "defmodule MyApp do\nend\n"},
            {"broken.ex", "defmodule MyApp do\n"},
            {"renders.ex.eex", "defmodule <%= @otp %> do\nend\n"},
            {"broken.ex.eex", "defmodule <%= @otp %> do\n"},
            {"notes.md", "defmodule MyApp do\n"}
          ] do
        path = Path.join(dir, name)
        File.write!(path, source)
        path
      end

    assert paths |> unparsed() |> Enum.map(&Path.basename/1) == ["broken.ex", "broken.ex.eex"]
  end

  @tag scenario: "platform/FR-098/S3"

  @tag subject: "platform/FR-098/S3/the-base-writes-what-was-recorded"
  test "the base writes what was recorded" do
    golden("base_plain", Base.files(@app, "plain"))
    golden("base_live", Base.files(@app, "live"))

    golden(
      "base_assigns",
      Base.files(@app, "live",
        port: 4100,
        operations?: true,
        routes: ~s(    get "/shop", ShopController, :show\n),
        paths: ~s(["/", "/shop"]),
        title: ~s("Shop"),
        head: "<meta />",
        body_attrs: ~s( class="dark"),
        body_end: "<footer />",
        dev_config: "\nconfig :shop_floor, :dev, true\n"
      )
    )
  end

  @tag scenario: "platform/FR-098/S3"

  @tag subject: "platform/FR-098/S3/accounts-write-what-was-recorded"
  test "accounts write what was recorded" do
    golden("accounts", wired(["accounts"], "account"))
    golden("organizations", wired(["accounts", "organizations"], "organization"))

    golden("accounts_parts", %{
      "domain.ex" => Accounts.Sources.domain(~w(User Token)),
      "claim_none.ex" => Accounts.Sources.claim([]),
      "claim.ex" => Accounts.Sources.claim(~w(Deal Note)),
      "roles.ex" =>
        Accounts.TeamSources.roles([{"owner", :all}, {"member", ["add_deal"]}], ["add_deal"])
    })
  end

  @tag scenario: "platform/FR-098/S3"

  @tag subject: "platform/FR-098/S3/subscriptions-write-what-was-recorded"
  test "subscriptions write what was recorded" do
    golden("subscriptions", billed(["accounts", "subscriptions"], "account"))

    golden(
      "subscriptions_organizations",
      billed(["accounts", "organizations", "subscriptions"], "organization")
    )
  end

  @tag scenario: "platform/FR-098/S3"

  @tag subject: "platform/FR-098/S3/the-owner-s-accounts-page-writes-what"
  test "the owner's accounts page writes what was recorded" do
    files =
      Base.files(@app, "live")
      |> Map.put("lib/#{@app}_web/controllers/owner_html.ex", """
      defmodule ShopFloorWeb.OwnerHTML do
        <ul class="owner-pages">
      end
      """)
      |> Map.put("lib/#{@app}/accounts/user.ex", "")

    golden("owner_accounts", Accounts.owner_area(files, @app))
  end
end
