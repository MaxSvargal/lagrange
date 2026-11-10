defmodule LagrangeGen.ItemMergeTest do
  use ExUnit.Case, async: true

  import Igniter.Test

  @product """
  defmodule Test.Content.Product do
    use Ash.Resource, otp_app: :test, domain: Test.Content, data_layer: AshPostgres.DataLayer

    actions do
      defaults [:read, :destroy, create: :*, update: :*]
    end

    attributes do
      uuid_primary_key :id

      attribute :name, :string do
        allow_nil? true
        public? true
      end

      attribute :price, :decimal do
        allow_nil? true
        public? true
      end
    end
  end
  """

  test "cart extends the application's own Product and reads its cents from `price`" do
    product =
      [files: %{"lib/test/content/product.ex" => @product}]
      |> test_project()
      |> Igniter.compose_task("lagrange_gen.gen.cart", [])
      |> source(Test.Content.Product)

    assert product =~ "attribute :price, :decimal"
    assert product =~ ~r/calculate :price_cents,\s+:integer/
    refute product =~ ~r/attribute\(?:price_cents/
    assert product =~ ~r/attribute\(?:slug, :string/
    assert product =~ ~r/identity\(?:unique_slug, \[:slug\]/

    for action <- ~w(create\ :add read\ :listed read\ :by_slug read\ :by_ids),
        do: assert(product =~ action)

    assert product =~ ~r/accept\(?\[:slug, :name, :description, :price, :currency/
    assert product =~ ~r/preparations do\s+prepare\(?build\(load: \[:price_cents\]\)/
  end

  test "every read of a decimal-priced Product carries its cents, once however often cart runs" do
    product =
      [files: %{"lib/test/content/product.ex" => @product}]
      |> test_project()
      |> Igniter.compose_task("lagrange_gen.gen.cart", [])
      |> apply_igniter!()
      |> Igniter.compose_task("lagrange_gen.gen.cart", [])
      |> source(Test.Content.Product)

    assert [_once] = Regex.scan(~r/load: \[:price_cents\]/, product)
  end

  test "cart writes its own Product when the application has none" do
    product =
      test_project()
      |> Igniter.compose_task("lagrange_gen.gen.cart", [])
      |> source(Test.Content.Product)

    assert product =~ ~r/attribute :price_cents, :integer/
    assert product =~ "create :add do"
    refute product =~ "load: [:price_cents]"
  end

  test "contact extends the application's own ContactMessage" do
    message =
      [
        files: %{
          "lib/test/content/contact_message.ex" => """
          defmodule Test.Content.ContactMessage do
            use Ash.Resource, otp_app: :test, domain: Test.Content, data_layer: AshPostgres.DataLayer

            attributes do
              uuid_primary_key :id
              attribute :email, :string, public?: true
            end
          end
          """
        }
      ]
      |> test_project()
      |> Igniter.compose_task("lagrange_gen.gen.contact", [])
      |> source(Test.Content.ContactMessage)

    assert message =~ ~r/attribute\(?:message, :string/
    assert message =~ ~r/create_timestamp\(?:inserted_at/
    assert message =~ "create :submit do"
    assert message =~ "read :newest_first do"
  end

  test "cart serves its page by controller on a site and by LiveView on an app" do
    site = Igniter.compose_task(test_project(), "lagrange_gen.gen.cart", [])
    assert {:ok, _found} = Igniter.Project.Module.find_module(site, TestWeb.CartHTML)
    assert {:error, _igniter} = Igniter.Project.Module.find_module(site, TestWeb.CartLive)
    assert source(site, TestWeb.CartController) =~ "def show(conn, _params)"

    app =
      [files: %{"lib/test_web/live.ex" => "defmodule TestWeb.Live do\nend\n"}]
      |> test_project()
      |> Igniter.compose_task("lagrange_gen.gen.cart", [])

    assert {:ok, _found} = Igniter.Project.Module.find_module(app, TestWeb.CartLive)
    assert {:error, _igniter} = Igniter.Project.Module.find_module(app, TestWeb.CartHTML)
  end

  defp source(igniter, module) do
    {:ok, {_igniter, source, _zipper}} = Igniter.Project.Module.find_module(igniter, module)
    Rewrite.Source.get(source, :content)
  end
end
