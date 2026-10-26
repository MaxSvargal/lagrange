defmodule Ops.ToolingTestsLiveInOpsTest do
  @moduledoc "`verification/FR-084`: no test under `apps/` names an `Ops.` module beyond its baseline row."
  use ExUnit.Case, async: true

  @root Path.expand("../..", __DIR__)
  @baseline "ops/baselines/ops_tests_in_apps.tsv"

  @tag scenario: "verification/FR-084/S1"
  test "the product test trees name no Ops module beyond the baseline" do
    assert findings(@root) == []
  end

  @tag :tmp_dir
  test "a test left under apps/ that names an Ops module is named", %{tmp_dir: root} do
    write(root, @baseline, "# rows\napps/a/test/kept_test.exs\t1\n")
    write(root, "apps/a/test/kept_test.exs", "Ops.Gates.list()\n")
    write(root, "apps/a/test/left_test.exs", "alias Ops.DomainGraph\n")
    write(root, "apps/a/test/plain_test.exs", "Axonn.Ops.Thing\n")

    assert findings(root) == [
             "apps/a/test/left_test.exs names 1 `Ops.` module reference(s); move it to ops/test"
           ]
  end

  @tag :tmp_dir
  test "a baseline row above its file's count must fall", %{tmp_dir: root} do
    write(root, @baseline, "apps/a/test/kept_test.exs\t3\n")
    write(root, "apps/a/test/kept_test.exs", "Ops.Gates.list()\n")

    assert findings(root) == [
             "apps/a/test/kept_test.exs names 1 `Ops.` module reference(s), its row says 3; lower the row in #{@baseline}"
           ]
  end

  defp findings(root) do
    allowed = baseline(root)
    found = scan(root)

    over =
      for {path, count} <- found, count > Map.get(allowed, path, 0) do
        if Map.has_key?(allowed, path),
          do:
            "#{path} names #{count} `Ops.` module reference(s), above its row; move it to ops/test",
          else: "#{path} names #{count} `Ops.` module reference(s); move it to ops/test"
      end

    stale =
      for {path, limit} <- allowed, Map.get(found, path, 0) < limit do
        "#{path} names #{Map.get(found, path, 0)} `Ops.` module reference(s), its row says #{limit}; lower the row in #{@baseline}"
      end

    Enum.sort(over ++ stale)
  end

  defp scan(root) do
    root
    |> Path.join("apps/*/test/**/*.{ex,exs}")
    |> Path.wildcard()
    |> Map.new(fn file ->
      {Path.relative_to(file, root),
       length(Regex.scan(~r/(?<![\w.])Ops\.[A-Z]/, File.read!(file)))}
    end)
    |> Map.reject(fn {_path, count} -> count == 0 end)
  end

  defp baseline(root) do
    root
    |> Path.join(@baseline)
    |> File.read!()
    |> String.split("\n", trim: true)
    |> Enum.reject(&String.starts_with?(&1, "#"))
    |> Map.new(fn row ->
      [path, count] = String.split(row, "\t")
      {path, String.to_integer(count)}
    end)
  end

  defp write(root, rel, body) do
    path = Path.join(root, rel)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, body)
  end
end
