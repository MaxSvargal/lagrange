defmodule Lagrange.Product.UpgradeRetargetNoticeTest do
  @moduledoc """
  `platform/FR-141`: the upgrade step that retargets a call names each call
  site it rewrote and the answers the new function gives.
  """
  # Sync: node_global -- Igniter's project build disturbs the shared Mix and code state the async suites read.
  use ExUnit.Case, async: false

  # protects: platform/FR-141 -- a product learns each call that now answers a refusal it never saw

  import Igniter.Test, only: [test_project: 1]

  alias Mix.Tasks.LagrangeKernel.Upgrade, as: KernelUpgrade

  @request """
  defmodule Test.Request do
    alias Lagrange.Engine

    def tell(run_id, name), do: Engine.signal(run_id, name, %{}, authorize?: false)
  end
  """

  @answer """
  defmodule Test.Answer do
    def answer(run_id) do
      Lagrange.Engine.signal(run_id, :answered, %{"answer" => "yes"}, [])
    end
  end
  """

  @both """
  defmodule Test.Both do
    alias Lagrange.Engine

    def tell(run_id), do: Engine.signal(run_id, :go, %{}, [])

    def ask(run_id),
      do: Engine.signal(run_id, :ask, %{}, [])
  end
  """

  @quiet """
  defmodule Test.Quiet do
    def run(run_id), do: Lagrange.Engine.get_run(run_id, authorize?: false)
  end
  """

  defp upgrade(files) do
    step = for {"2917ace1", _, _} = step <- KernelUpgrade.steps(nil, "old", "new"), do: step

    [files: files]
    |> test_project()
    |> Lagrange.Product.Upgrade.run("old", "new", step)
  end

  # As Igniter prints them: it keeps the newest first.
  defp signal_notices(igniter),
    do: igniter.notices |> Enum.reverse() |> Enum.filter(&(&1 =~ "signal/4"))

  defp content(igniter, path),
    do: igniter.rewrite |> Rewrite.source!(path) |> Rewrite.Source.get(:content)

  @tag scenario: "platform/FR-141/S1"
  test "two files calling the engine's signal get one notice each, naming file, line and the refusal" do
    igniter = upgrade(%{"lib/test/request.ex" => @request, "lib/test/answer.ex" => @answer})

    for path <- ["lib/test/request.ex", "lib/test/answer.ex"] do
      assert content(igniter, path) =~ "Lagrange.Engine.Port.AgentRuns.signal("
      refute content(igniter, path) =~ "Engine.signal("
    end

    notices = signal_notices(igniter)
    assert length(notices) == 2

    assert Enum.sort(Enum.map(notices, &(&1 |> String.split(" ", parts: 2) |> hd()))) ==
             ["lib/test/answer.ex:3", "lib/test/request.ex:4"]

    for notice <- notices do
      assert notice =~ "Lagrange.Engine.Port.AgentRuns.signal/4"
      assert notice =~ "{:error, %Refused{reason: :run_finished}}"
    end
  end

  @tag subject: "Lagrange.Product.Upgrade.rename_call/4/one-notice-per-call"
  test "two calls in one file get two notices, one per line" do
    igniter = upgrade(%{"lib/test/both.ex" => @both})

    assert [first, second] = signal_notices(igniter)
    assert first =~ ~r/^lib\/test\/both\.ex:4 /
    assert second =~ ~r/^lib\/test\/both\.ex:7 /
  end

  @tag scenario: "platform/FR-141/S2"
  test "a product with no call of the engine's signal changes nothing and gets no notice" do
    igniter = upgrade(%{"lib/test/quiet.ex" => @quiet})

    assert content(igniter, "lib/test/quiet.ex") == @quiet
    assert signal_notices(igniter) == []
  end
end
