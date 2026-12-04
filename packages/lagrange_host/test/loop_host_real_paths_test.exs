# protects: a loop_host role test writes nothing under the host's own /etc, /usr/local, /srv or a home: every default the play writes there is overridden into the test's tmp_dir, and a converge leaves the real paths as it found them
defmodule LagrangeHost.LoopHostRealPathsTest do
  use ExUnit.Case, async: true

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  import LagrangeHost.LoopHostCase
  import LagrangeHost.LoopHostCheckoutsCase

  @files ~w(accounts_exist.yml retire.yml mirrors.yml checkouts.yml)

  defp watched do
    real = real_defaults()

    for name <- real_paths(@files, %{}),
        path = real[name],
        not String.contains?(path, "{{"),
        into: %{},
        do: {path, stamp(path)}
  end

  defp stamp(path) do
    case File.lstat(path, time: :posix) do
      {:ok, stat} -> {stat.type, stat.size, stat.mtime, stat.ctime, stat.inode}
      {:error, reason} -> reason
    end
  end

  test "a play that leaves a written real path at its default is named before it runs" do
    assert "lagrange_loop_pool_sudoers" in real_paths(@files, %{})
    assert "lagrange_loop_stable_tag" in real_paths(@files, %{})

    refute "lagrange_loop_pool_sudoers" in real_paths(@files, %{
             "lagrange_loop_pool_sudoers" => "/tmp/x/sudoers.d/lagrange-loop-pool"
           })
  end

  @tag :local_play
  @tag timeout: 300_000
  test "the shared converge leaves every real path it would write untouched", %{tmp_dir: dir} do
    seed_clone(dir, seed_mirror(dir))
    before = watched()
    assert Map.has_key?(before, "/etc/sudoers.d/lagrange-loop-pool")

    assert {out, 0} = converge(dir, %{"name" => "dev1"}, tasks: @files)

    assert watched() == before, out
  end
end
