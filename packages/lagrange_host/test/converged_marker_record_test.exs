# protects: deployment/FR-442 the converged marker keeps its first line loop_host and names the commit, a dirty tree, the source and the host's time of each converge, and its presence still refuses a local play
# guards: loop_host tasks/marker.yml LagrangeHost.Source.extra_vars/1
defmodule LagrangeHost.ConvergedMarkerRecordTest do
  # Sync: app_env -- S3 sets the :converged_marker key of the :lagrange_host application env.
  use ExUnit.Case, async: false

  import LagrangeHost.LoopHostCase, only: [play: 4, user: 0, write_bins: 2]

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag timeout: 300_000

  @a "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
  @b "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"

  defp group, do: "id" |> System.cmd(["-gn"]) |> elem(0) |> String.trim()

  defp marker(dir), do: Path.join(dir, "etc/lagrange/host-converged")

  # The host clock is the `date` on the play's PATH; the operator's clock never reaches it.
  defp converge(dir, source, at) do
    write_bins(dir, %{"date" => "#!/bin/sh\necho #{at}\n"})

    {out, status} =
      play(
        dir,
        %{
          "lagrange_loop_converged_marker" => marker(dir),
          "lagrange_loop_marker_owner" => user(),
          "lagrange_loop_marker_group" => group(),
          "lagrange_loop_mirror_root" => "/srv/git",
          "lagrange_source" => source
        },
        ["marker.yml"],
        []
      )

    assert status == 0, out
    File.read!(marker(dir))
  end

  @tag :local_play
  @tag scenario: "deployment/FR-442/S1"
  test "a converge writes its commit, the source and the host's time", %{tmp_dir: dir} do
    text =
      converge(dir, %{"commit" => @a, "ref" => "main", "dirty" => false}, "2026-11-19T08:00:00Z")

    assert ["loop_host" | rest] = String.split(text, "\n", trim: true)
    assert "commit: #{@a}" in rest
    assert "source: /srv/git/lagrange.git main" in rest
    assert "at: 2026-11-19T08:00:00Z" in rest
    refute "dirty: true" in rest
  end

  @tag :local_play
  @tag scenario: "deployment/FR-442/S2"
  test "a second converge names the new commit and time, and a dirty tree", %{tmp_dir: dir} do
    converge(dir, %{"commit" => @a, "ref" => "main", "dirty" => false}, "2026-11-19T08:00:00Z")

    text =
      converge(dir, %{"commit" => @b, "ref" => "main", "dirty" => true}, "2026-11-20T09:30:00Z")

    assert ["loop_host" | rest] = String.split(text, "\n", trim: true)
    assert "commit: #{@b}" in rest
    refute "commit: #{@a}" in rest
    assert "dirty: true" in rest
    assert "at: 2026-11-20T09:30:00Z" in rest
  end

  @tag :local_play
  @tag scenario: "deployment/FR-442/S3"
  test "a marker in the new form still refuses a local play", %{tmp_dir: dir} do
    converge(dir, %{"commit" => @a, "ref" => "main", "dirty" => false}, "2026-11-19T08:00:00Z")
    before = Application.fetch_env(:lagrange_host, :converged_marker)

    on_exit(fn ->
      case before do
        {:ok, path} -> Application.put_env(:lagrange_host, :converged_marker, path)
        :error -> Application.delete_env(:lagrange_host, :converged_marker)
      end
    end)

    Application.put_env(:lagrange_host, :converged_marker, marker(dir))

    assert {:error, reason} =
             LagrangeHost.LocalPlay.cmd(~w(--from ansible-core ansible-playbook play.yml),
               cd: dir
             )

    assert reason =~ marker(dir)
  end

  test "the play gets the commit, the ref and the dirty flag" do
    assert ["-e", json] =
             LagrangeHost.Source.extra_vars(%{commit: @a, ref: "main", dirty: true})

    assert JSON.decode!(json)["lagrange_source"] == %{
             "commit" => @a,
             "ref" => "main",
             "dirty" => true
           }
  end
end
