defmodule Ops.Gates.DockerVolumesTest do
  use ExUnit.Case, async: true

  alias Ops.Gates.SourceRules

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  defp findings(dir, rel, body) do
    path = Path.join(dir, rel)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, body)
    SourceRules.load()
    SourceRules.findings(dir, "docker_rm_keeps_volumes")
  end

  @tag subject: "testing/FR-933/S1"
  test "a removal without -v fails and names the line", %{tmp_dir: dir} do
    for {rel, body} <- [
          {"ops/lib/a.ex", ~S|System.cmd("docker", ["rm", "-f", id])|},
          {"packages/p/lib/b.ex", ~S|docker(["rm", "-f", name], run)|},
          {"packages/p/lib/c.ex", ~S|runner.("docker", ["rm", container], [])|},
          {"ops/scripts/d.sh", "\n  docker rm -f \"$id\"\n"}
        ] do
      assert Enum.any?(findings(dir, rel, body), &(&1.file == rel)), rel
      File.rm!(Path.join(dir, rel))
    end
  end

  test "a removal with -v, another docker command and prose all pass", %{tmp_dir: dir} do
    for {rel, body} <- [
          {"ops/lib/a.ex", ~S|System.cmd("docker", ["rm", "-f", "-v", id])|},
          {"ops/lib/b.ex", ~S|run.("docker", ["image", "rm", tag], [])|},
          {"ops/lib/c.ex", ~S|@moduledoc "an operator's `docker rm` breaks it"|},
          {"ops/scripts/d.sh", "docker rm -fv \"$id\"\n"},
          {"ops/scripts/e.sh", "docker rm -v -f \"$id\"\n"}
        ] do
      assert findings(dir, rel, body) == [], rel
      File.rm!(Path.join(dir, rel))
    end
  end
end
