defmodule LagrangeGen.OwnerListTest do
  @moduledoc "`lagrange_gen.gen.owner_list` puts a resource's rows on `/owner` (`platform/FR-273`)."
  use ExUnit.Case, async: true

  import Igniter.Test

  @order """
  defmodule Test.Content.Order do
    use Ash.Resource, otp_app: :test, domain: Test.Content, data_layer: AshPostgres.DataLayer

    attributes do
      uuid_primary_key :id
      attribute :email, :string, public?: true
      create_timestamp :inserted_at, public?: true
    end
  end
  """

  defp project, do: test_project(files: %{"lib/test/content/order.ex" => @order})

  @tag scenario: "platform/FR-273/S1"
  test "the owner page lists the resource's rows newest first, with its test, once" do
    igniter =
      project()
      |> Igniter.compose_task("lagrange_gen.gen.owner_list", ["Order"])
      |> Igniter.compose_task("lagrange_gen.gen.owner_list", ["Test.Content.Booking"])

    owner = source(igniter, TestWeb.OwnerHTML)
    assert owner =~ ~s(<TestWeb.OwnerLists.rows resource={Test.Content.Order} title="Orders" />)

    assert owner =~
             ~s(<TestWeb.OwnerLists.rows resource={Test.Content.Booking} title="Bookings" />)

    assert owner =~ ~s(<ul class="owner-pages">)

    lists = source(igniter, TestWeb.OwnerLists)
    assert lists =~ "Ash.Query.sort(query, [{field, :desc}])"
    assert lists =~ "Ash.Resource.Info.public_attributes(resource)"

    assert source(igniter, TestWeb.OwnerOrderListTest) =~
             ~s(assert_has(".owner-list h2", text: "Orders"\))

    again =
      igniter
      |> apply_igniter!()
      |> Igniter.compose_task("lagrange_gen.gen.owner_list", ["Order"])
      |> source(TestWeb.OwnerHTML)

    assert [_once] = Regex.scan(~r/resource=\{Test\.Content\.Order\}/, again)
  end

  @tag scenario: "platform/FR-273/S2"
  test "the coder's generator menu offers it" do
    assert Mix.Task.shortdoc(Mix.Tasks.LagrangeGen.Gen.OwnerList) =~ "/owner"
  end

  defp source(igniter, module) do
    {:ok, {_igniter, source, _zipper}} = Igniter.Project.Module.find_module(igniter, module)
    Rewrite.Source.get(source, :content)
  end
end
