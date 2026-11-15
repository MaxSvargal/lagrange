# protects: coding-loop/FR-366/S2 the loop_host role gives the steward its own account's
# files (policy, environment, sudoers lines for staging rows, service and timer) and none
# of them names a production host or key; an environment that would is refused.
defmodule LagrangeHost.LoopHostStewardTest do
  use ExUnit.Case, async: true

  import LagrangeHost.LoopHostCase, only: [play: 4, user: 0]

  @moduletag :local_play
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag timeout: 300_000

  @production ["prod.example.com", "10.9.8.7"]

  defp converge(dir, env) do
    for d <- ["sudoers.d", "units"], do: File.mkdir_p!(Path.join(dir, d))

    play(
      dir,
      %{
        "lagrange_steward_create_account" => false,
        "lagrange_steward_file_owner" => user(),
        "lagrange_steward_etc" => Path.join(dir, "etc/lagrange"),
        "lagrange_steward_sudoers" => Path.join(dir, "sudoers.d/lagrange-steward"),
        "lagrange_steward_unit_dir" => Path.join(dir, "units"),
        "lagrange_steward_policy" => "[allow: []]\n",
        "lagrange_steward_env" => env,
        "lagrange_production_hosts" => @production,
        "lagrange_serve_rows" => [
          %{"name" => "product-staging", "staging" => true},
          %{"name" => "product", "staging" => false}
        ]
      },
      ["steward.yml"],
      []
    )
  end

  defp files(dir) do
    for sub <- ["etc/lagrange", "sudoers.d", "units"],
        name <- File.ls!(Path.join(dir, sub)),
        into: %{},
        do: {Path.join(sub, name), File.read!(Path.join([dir, sub, name]))}
  end

  @tag scenario: "coding-loop/FR-366/S2"
  test "the steward's environment and files name no production host or key", %{tmp_dir: dir} do
    {out, 0} = converge(dir, %{"LAGRANGE_MIRROR" => "/srv/git/lagrange.git"})
    files = files(dir)

    assert Map.keys(files) |> Enum.sort() == [
             "etc/lagrange/steward.env",
             "etc/lagrange/steward.exs",
             "sudoers.d/lagrange-steward",
             "units/lagrange-steward.service",
             "units/lagrange-steward.timer"
           ],
           out

    for {name, text} <- files, host <- @production, do: refute(text =~ host, name)
    for {name, text} <- files, do: refute(text =~ ~r/id_(rsa|ed25519)|\.pem|IdentityFile/, name)

    assert files["sudoers.d/lagrange-steward"] =~
             "lagrange-steward ALL=(root) NOPASSWD: /usr/local/sbin/lagrange-serve product-staging *"

    refute files["sudoers.d/lagrange-steward"] =~ "lagrange-serve product *"
    assert files["units/lagrange-steward.service"] =~ "User=lagrange-steward"
    assert files["etc/lagrange/steward.env"] =~ "GATEHOUSE_ACTOR=steward"
  end

  test "an environment naming a production host is refused", %{tmp_dir: dir} do
    {out, status} = converge(dir, %{"LAGRANGE_DEPLOY" => "ssh://deploy@prod.example.com"})

    assert status != 0
    assert out =~ "names a production host or a key"
    refute File.exists?(Path.join(dir, "etc/lagrange/steward.env"))
  end

  test "an environment carrying a key is refused", %{tmp_dir: dir} do
    {out, status} = converge(dir, %{"PRODUCTION_SSH_KEY" => "/home/x/.ssh/id_ed25519"})

    assert status != 0
    assert out =~ "names a production host or a key"
  end
end
