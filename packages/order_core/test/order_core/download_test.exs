defmodule OrderCore.DownloadTest do
  use ExUnit.Case, async: true

  alias OrderCore.Fulfilment.Download
  alias OrderCore.Sources.Unlimited
  alias OrderCore.Store

  @now ~U[2026-12-07 12:00:00Z]
  @secret String.duplicate("s", 64)

  setup do
    store = Store.Memory.start()
    :ok = Unlimited.put(store, "ebook", %{amount: 1500, currency: "USD", title: "Ebook"})

    {:ok, order} =
      OrderCore.place(store, [%{source: Unlimited, ref: "ebook", quantity: 1, kind: :download}],
        now: @now
      )

    {:ok, order} = OrderCore.start_payment(store, order.id)
    payment = %{status: :succeeded, amount: 1500, currency: "USD", ref: "pay-" <> order.id}
    {:ok, order} = OrderCore.payment_fetched(store, order.id, payment)
    [line] = order.lines

    %{
      store: store,
      order: order,
      opts: [store: store, secret: @secret, now: @now],
      download_line: line
    }
  end

  @tag scenario: "billing/FR-1965/S1"
  test "the sixth download is refused with a way to ask for a new link", ctx do
    {:ok, link} = Download.fulfil(ctx.order, ctx.download_line, ctx.opts)

    for _ <- 1..5,
        do: assert({:ok, %{order_id: _, ref: "ebook"}} = Download.fetch(link, ctx.opts))

    assert {:error, :used_up} = Download.fetch(link, ctx.opts)

    assert {:ok, renewed} = Download.renew(ctx.order.id, "ebook", ctx.opts)
    assert {:ok, %{ref: "ebook"}} = Download.fetch(renewed, ctx.opts)

    later = Keyword.put(ctx.opts, :now, DateTime.add(@now, 7 * 86_400))
    assert {:error, :expired} = Download.fetch(renewed, later)
    assert {:error, :invalid} = Download.fetch(renewed <> "x", ctx.opts)
    assert {:error, :invalid} = Download.fetch(renewed, Keyword.put(ctx.opts, :secret, "other"))
  end

  @tag scenario: "billing/FR-1965/S2"
  test "a refunded order's link stops", ctx do
    {:ok, link} = Download.fulfil(ctx.order, ctx.download_line, ctx.opts)
    assert {:ok, _download} = Download.fetch(link, ctx.opts)

    {:ok, %{state: :refunded}} = OrderCore.refund(ctx.store, ctx.order.id)

    assert {:error, :refunded} = Download.fetch(link, ctx.opts)
    assert {:error, :refunded} = Download.renew(ctx.order.id, "ebook", ctx.opts)
  end
end
