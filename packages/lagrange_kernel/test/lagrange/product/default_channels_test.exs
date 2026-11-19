defmodule Lagrange.Product.DefaultChannelsTest do
  @moduledoc """
  `accounts/FR-094/S1`: a subject's default channels are declared next to it,
  and one the release does not declare fails the product's compile.
  """
  # protects: a declared default channel is one the release can deliver on
  use ExUnit.Case, async: true

  alias Lagrange.Product.Info

  defmodule Defaults do
    use Lagrange.Product

    identity do
      name("Defaults")
      currency(:usd)
    end

    notifications do
      subject(:report_ready,
        sender: Lagrange.Accounts.Notification.Senders.SendMemberJoinedEmail,
        default: [:pager]
      )

      subject(:report_failed,
        sender: Lagrange.Accounts.Notification.Senders.SendMemberJoinedEmail,
        default: true
      )

      subject(:report_kept, sender: Lagrange.Accounts.Notification.Senders.SendMemberJoinedEmail)
      channel(:pager, adapter: Lagrange.Accounts.Notification.InApp)
    end
  end

  defp compile_error(name, default) do
    error =
      assert_raise Spark.Error.DslError, fn ->
        Code.compile_string(
          """
          defmodule Lagrange.Product.DefaultChannelsTest.#{name} do
            use Lagrange.Product

            identity do
              name("#{name}")
              currency(:usd)
            end

            notifications do
              subject(:report_ready, sender: Lagrange.Accounts.Notification.Senders.SendMemberJoinedEmail, default: #{inspect(default)})
            end
          end
          """,
          "fixture_product.ex"
        )
      end

    Exception.message(error)
  end

  @tag scenario: "accounts/FR-094/S1"
  test "a default channel the release does not declare fails the compile" do
    message = compile_error("Fax", [:fax])
    assert message =~ ":report_ready"
    assert message =~ ":fax"
    assert message =~ "fixture_product.ex"
  end

  @tag subject: "Lagrange.Product.Subject/default-normalized-to-channels"
  test "a boolean default reads as email or none, a list as itself" do
    channels = Map.new(Info.subjects(Defaults), &{&1.name, &1.default_channels})
    assert channels == %{report_ready: [:pager], report_failed: [:email], report_kept: []}
  end
end
