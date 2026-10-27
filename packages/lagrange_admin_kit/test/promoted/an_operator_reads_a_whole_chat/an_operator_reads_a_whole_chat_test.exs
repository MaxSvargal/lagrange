# Promoted from openspec/changes/an-operator-reads-a-whole-chat/contract/an_operator_reads_a_whole_chat_test.exs.
# A scenario test stops running the day its change is archived.

defmodule Lagrange.Promoted.AnOperatorReadsAWholeChat.AnOperatorReadsAWholeChatTest do
  @moduledoc """
  `admin-console/FR-053` -- a thread's page opens on its latest messages and
  reads the earlier ones a page at a time, back to the first, each message
  once and none skipped.

  The messages are seeded with their `inserted_at` set, as a conversation
  written over time would carry it: sending 230 of them through the Studio is
  not what this grades.
  """
  use LagrangeAdminKit.ConnCase, async: true

  import Phoenix.LiveViewTest


  alias Lagrange.Platform.TestSupport.Generators

  @moduletag given: [:tenant, :operator, scope: :platform_admin]
  @moduletag signed_in: :operator
  setup %{scope: scope} do
    run = Lagrange.Engine.Test.Generators.Engine.run(scope: scope)

    %{run: run}
  end

  defp seed(ctx, count, stamp) do
    Ash.Seed.seed!(
      Lagrange.Engine.Message,
      for n <- 1..count do
        %{
          tenant_id: ctx.tenant.id,
          thread_id: ctx.run.thread_id,
          run_id: ctx.run.id,
          body: "entry ##{String.pad_leading(Integer.to_string(n), 3, "0")}",
          addressee_kind: :role,
          fate: :delivered,
          inserted_at: stamp.(n)
        }
      end
    )
  end

  defp one_a_second(n), do: DateTime.add(~U[2026-01-01 00:00:00.000000Z], n, :second)
  defp the_same_instant(_n), do: ~U[2026-01-01 00:00:00.000000Z]

  defp shown(view) do
    ~r/entry #(\d{3})/
    |> Regex.scan(render(view), capture: :all_but_first)
    |> Enum.map(fn [n] -> String.to_integer(n) end)
  end

  describe "admin-console/FR-053/S1" do
    @describetag scenario: "admin-console/FR-053/S1"

    @tag subject: "admin-console/FR-053/S1/a-long-chat-opens-on-its-latest"
    test "a long chat opens on its latest messages and goes back a page at a time", ctx do
      seed(ctx, 230, &one_a_second/1)

      {:ok, view, _html} = live(ctx.conn, "/threads/#{ctx.run.thread_id}")
      assert shown(view) == Enum.to_list(131..230)
      assert has_element?(view, "#earlier-messages")

      view |> element("#earlier-messages") |> render_click()
      assert shown(view) == Enum.to_list(31..230)

      view |> element("#earlier-messages") |> render_click()
      assert shown(view) == Enum.to_list(1..230)
      refute has_element?(view, "#earlier-messages")
    end

    @tag subject: "admin-console/FR-053/S1/one-message-past-a-page-is-reachable"
    test "one message past a page is reachable", ctx do
      seed(ctx, 101, &one_a_second/1)

      {:ok, view, _html} = live(ctx.conn, "/threads/#{ctx.run.thread_id}")
      assert shown(view) == Enum.to_list(2..101)

      view |> element("#earlier-messages") |> render_click()
      assert shown(view) == Enum.to_list(1..101)
      refute has_element?(view, "#earlier-messages")
    end
  end

  describe "admin-console/FR-053/S2" do
    @describetag scenario: "admin-console/FR-053/S2"

    test "messages written at one instant are neither repeated nor skipped at a page edge", ctx do
      seed(ctx, 250, &the_same_instant/1)

      {:ok, view, _html} = live(ctx.conn, "/threads/#{ctx.run.thread_id}")
      assert length(shown(view)) == 100

      view |> element("#earlier-messages") |> render_click()
      view |> element("#earlier-messages") |> render_click()

      all = shown(view)
      assert length(all) == 250
      assert Enum.sort(all) == Enum.to_list(1..250)
      refute has_element?(view, "#earlier-messages")
    end
  end

  describe "admin-console/FR-053/S3" do
    @describetag scenario: "admin-console/FR-053/S3"

    test "a chat of exactly one page offers nothing earlier and claims no cut", ctx do
      seed(ctx, 100, &one_a_second/1)

      {:ok, view, _html} = live(ctx.conn, "/threads/#{ctx.run.thread_id}")
      assert shown(view) == Enum.to_list(1..100)
      refute has_element?(view, "#earlier-messages")
      refute render(view) =~ "The latest 100"
    end
  end
end
