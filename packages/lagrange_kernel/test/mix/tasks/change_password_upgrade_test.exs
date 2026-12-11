defmodule Mix.Tasks.ChangePasswordUpgradeTest do
  @moduledoc """
  The kernel upgrader names each product run of `:change_password` whose actor
  is not the person it changes, which the action refuses (`accounts/FR-068`).
  """
  # Sync: node_global -- Igniter's project build disturbs the shared Mix and code state the async suites read.
  use ExUnit.Case, async: false

  # protects: accounts/FR-068 -- a product learns at upgrade each place another actor changes a password

  import Igniter.Test, only: [test_project: 1]

  @admin """
  defmodule Test.Admin do
    def reset(admin, user, params) do
      user
      |> Ash.Changeset.for_update(:change_password, params, actor: admin)
      |> Ash.update()
    end

    def force(admin, user, params),
      do: Ash.update(user, params, action: :change_password, actor: admin)

    def unnamed(user, params), do: Ash.Changeset.for_update(user, :change_password, params)

    def rename(admin, user, params),
      do: Ash.update(user, params, action: :update_profile, actor: admin)
  end
  """

  @own """
  defmodule Test.Settings do
    def change(user, params) do
      user
      |> Ash.Changeset.for_update(:change_password, params, actor: user)
      |> Ash.update()
    end

    def change!(user, params),
      do: Ash.update!(user, params, action: :change_password, actor: user)

    def change_with(user, params, opts),
      do: Ash.Changeset.for_update(user, :change_password, params, [{:actor, user} | opts])
  end
  """

  defp upgrade(files) do
    [files: files]
    |> test_project()
    |> Igniter.compose_task("lagrange_kernel.upgrade", ["old", "new"])
  end

  defp change_password_notices(igniter),
    do: igniter.notices |> Enum.reverse() |> Enum.filter(&(&1 =~ "accounts/FR-068"))

  @tag subject: "Mix.Tasks.LagrangeKernel.Upgrade/names-change-password-for-another"
  test "each run of :change_password for another actor gets a notice naming its line" do
    igniter = upgrade(%{"lib/test/admin.ex" => @admin})

    notices =
      Enum.sort_by(
        change_password_notices(igniter),
        &(&1 |> String.split([":", " "]) |> Enum.at(1) |> String.to_integer())
      )

    assert Enum.map(notices, &hd(String.split(&1, " "))) == [
             "lib/test/admin.ex:4",
             "lib/test/admin.ex:9",
             "lib/test/admin.ex:11"
           ]

    assert Enum.at(notices, 0) =~ "Ash.Changeset.for_update/4"
    assert Enum.at(notices, 1) =~ "Ash.update/3"
    assert hd(notices) =~ "reset mail"

    assert igniter.rewrite
           |> Rewrite.source!("lib/test/admin.ex")
           |> Rewrite.Source.get(:content) == @admin
  end

  @tag subject: "Mix.Tasks.LagrangeKernel.Upgrade/quiet-when-the-person-changes-their-own"
  test "a product whose actor is the person changed gets no notice" do
    assert change_password_notices(upgrade(%{"lib/test/settings.ex" => @own})) == []
  end
end
