# protects: a converge names the Lagrange commit it converges from, warns off the pin and goes on (deployment/FR-474)
defmodule LagrangeHost.HostConvergeSourceTest do
  # Sync: cwd -- the task reads the declaration from the working directory
  use ExUnit.Case, async: false

  import ExUnit.CaptureIO

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @fixtures Path.expand("fixtures", __DIR__)

  defp git(dir, args) do
    {out, 0} = System.cmd("git", ["-C", dir | args], stderr_to_stdout: true)
    String.trim(out)
  end

  defp checkout(dir) do
    lagrange = Path.join(dir, "lagrange")
    File.mkdir_p!(lagrange)
    git(lagrange, ~w(init -q -b main))
    File.write!(Path.join(lagrange, "README.md"), "one\n")
    git(lagrange, ~w(add README.md))

    git(
      lagrange,
      ~w(-c user.name=t -c user.email=t@example.com commit -q -m one)
    )

    {lagrange, git(lagrange, ~w(rev-parse HEAD))}
  end

  defp root(dir) do
    root = Path.join(dir, "repo")
    File.cp_r!(Path.join(@fixtures, "loop_host"), root)
    config = LagrangeHost.load(root)
    derived = LagrangeHost.Playbook.derive(config, root, [], [LagrangeHost.package_roles()])
    LagrangeHost.Playbook.write(LagrangeHost.Playbook.dir(config, root), derived)
    root
  end

  defp planned(root, lagrange) do
    test = self()

    out =
      File.cd!(root, fn ->
        capture_io(fn ->
          Mix.Tasks.Host.Converge.run(["--dry-run"],
            tools: fn _, _ -> :ok end,
            runner: fn _exe, args, _opts ->
              send(test, {:args, args})
              {"", 0}
            end,
            dirs: [LagrangeHost.package_roles()],
            lagrange_checkout: lagrange
          )
        end)
      end)

    assert_received {:args, args}
    {out, args}
  end

  @tag scenario: "deployment/FR-474/S1"
  test "a repository with no pin warns and converges", %{tmp_dir: dir} do
    {lagrange, commit} = checkout(dir)
    {out, args} = planned(root(dir), lagrange)

    assert out =~
             ~r/^warn lagrange #{commit} \(main\) from #{Regex.escape(lagrange)}; .*lagrange_source/m,
           out

    assert out =~ ~r/^ok converge checked$/m

    assert Enum.any?(Enum.chunk_every(args, 2, 1), fn
             ["-e", json] -> JSON.decode!(json)["lagrange_source"]["commit"] == commit
             _ -> false
           end)
  end

  @tag scenario: "deployment/FR-474/S2"
  test "a checkout at the pin", %{tmp_dir: dir} do
    {lagrange, commit} = checkout(dir)
    root = root(dir)

    File.write!(
      Path.join(root, "mix.lock"),
      ~s|%{\n  "lagrange": {:git, "https://example.com/lagrange.git", "#{commit}", [ref: "#{commit}"]},\n}\n|
    )

    {out, _args} = planned(root, lagrange)
    assert out =~ ~r/^ok lagrange #{commit} \(main\), the pin$/m, out
  end
end
