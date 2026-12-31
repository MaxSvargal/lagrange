defmodule Lagrange.TestKit.ScreenActionsTest do
  @moduledoc "`verification/FR-1237`: a product screen's controls answer through their actions."
  # Sync: the screen notes share one ETS table across the suite's processes.
  use ExUnit.Case, async: false

  @endpoint Lagrange.TestKitWeb.Fixture.Endpoint

  alias Lagrange.TestKitWeb.Fixture.{ScreenNote, ScreenProduct, Screens}

  defp check(route) do
    LagrangeWeb.ScreenActions.check(
      route: route,
      control: "[data-action]",
      map: &ScreenProduct.control/1,
      product: ScreenProduct,
      seed: &ScreenProduct.seed/1,
      sign_in: &ScreenProduct.sign_in/3,
      endpoint: @endpoint
    )
  end

  @tag subject: "verification/FR-1237/a-sound-screen-passes"
  test "a screen whose controls follow their policies passes" do
    assert [] = check("/test/screen/sound")
  end

  @tag scenario: "verification/FR-1237/S1"
  test "a button shown to a refused actor fails" do
    failures = check("/test/screen/shown")
    assert failure = Enum.find(failures, &(&1 =~ ":viewer"))
    assert failure =~ ~s(data-action="archive")
    assert failure =~ "Ash.can? false"
  end

  @tag scenario: "verification/FR-1237/S2"
  test "a forged event is refused and changes nothing" do
    assert [failure] = check("/test/screen/forged")
    assert failure =~ ":viewer: the forged event \"archive\""
    assert failure =~ "changed #{inspect(Lagrange.TestKitWeb.Fixture.ScreenNote)}'s rows"
  end

  @tag scenario: "verification/FR-1237/S3"
  test "a button that runs another action fails" do
    failures = check("/test/screen/swapped")
    assert failure = Enum.find(failures, &(&1 =~ ":owner: pressing"))
    assert failure =~ "ran :destroy, declared :archive"
  end

  for {route, where} <- [sound: "the LiveView process", task: "a task it starts"] do
    @tag subject: "verification/FR-1237/a-foreign-write-is-not-counted"
    test "a press counts its action run in #{where}, not the write of another test meanwhile" do
      other = spawn_link(&other_test/0)
      handler = {__MODULE__, make_ref()}
      # Ash reports an update it runs atomically on one record as `:action`.
      archive =
        for type <- [:update, :action],
            do: [:ash, Ash.Domain.Info.short_name(Screens), type, :start]

      config = {self(), other}
      :ok = :telemetry.attach_many(handler, archive, &__MODULE__.write_meanwhile/4, config)
      on_exit(fn -> :telemetry.detach(handler) end)

      assert [] = check("/test/screen/#{unquote(route)}")
      assert_received {:wrote_during_press, ^other}
    end
  end

  # Runs in the process that archives: the other test creates a note before the archive goes on.
  def write_meanwhile(_event, _measurements, _metadata, {test, other}) do
    send(other, {:write, self()})

    receive do
      {:written, ^other} -> send(test, {:wrote_during_press, other})
    end
  end

  # A process with no link of `$callers` or `$ancestors` to the walk, as another async test is.
  # It removes its note: the ETS table is shared, where another test has a sandbox of its own.
  defp other_test do
    receive do
      {:write, from} ->
        ScreenNote
        |> Ash.create!(%{tenant_id: Ash.UUID.generate(), title: "Foreign"})
        |> Ash.destroy!(authorize?: false)

        send(from, {:written, self()})
        other_test()
    end
  end

  describe "as a suite" do
    use LagrangeWeb.ScreenActions,
      route: "/test/screen/sound",
      control: "[data-action]",
      map: &ScreenProduct.control/1,
      product: ScreenProduct,
      seed: &ScreenProduct.seed/1,
      sign_in: &ScreenProduct.sign_in/3
  end
end
