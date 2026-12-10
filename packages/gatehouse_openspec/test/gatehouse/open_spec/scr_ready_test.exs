defmodule Gatehouse.OpenSpec.ScrReadyTest do
  # protects: verification/FR-9148 an open SCR that names a task makes it unready, in both written forms
  use ExUnit.Case, async: true

  import Gatehouse.OpenSpec.TreeFixture

  alias Gatehouse.OpenSpec.{Ready, Tasks}

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @tasks """
  ## 1. One

  - [ ] 1.2 Do one in `lib/a.ex`.

  ## 3. Three

  - [ ] 3.4 Do two in `lib/b.ex`.

  ## 14. Late

  - [ ] 14.1 Do three in `lib/c.ex`.
  """

  defp findings(root, kinds \\ [:scr, :scr_unread]) do
    root
    |> Ready.tasks("c", Tasks.parse(@tasks), defined: MapSet.new())
    |> Enum.filter(&(&1.kind in kinds))
  end

  defp put_scr(root, name, body), do: put(root, "openspec/changes/c/scr/#{name}", body)

  setup %{tmp_dir: root} do
    config(root, [])
    change(root, "c", %{"tasks.md" => @tasks})
    :ok
  end

  @tag scenario: "verification/FR-9148/S1"
  test "a range across groups names a later task", %{tmp_dir: root} do
    put_scr(root, "001-x.md", "# SCR\n\nTasks: 1.2-13.2\n")

    assert [%{task: "1.2"} = a, %{task: "3.4"} = b] =
             Enum.sort_by(findings(root), & &1.task)

    for f <- [a, b] do
      assert f.kind == :scr
      assert f.level == :error
      assert f.message =~ "scr/001-x.md"
    end
  end

  @tag scenario: "verification/FR-9148/S2"
  test "an accepted SCR names nothing", %{tmp_dir: root} do
    put_scr(root, "001-x.md", "# SCR\n\nStatus: accepted\n\nTasks: 1.2-13.2\n")
    assert findings(root) == []

    for status <- ~w(applied rejected withdrawn superseded) do
      put_scr(root, "001-x.md", "# SCR\n\nStatus: #{status}\n\nTasks: 1.2-13.2\n")
      assert findings(root) == [], status
    end
  end

  @tag scenario: "verification/FR-9148/S3"
  test "the Covers form and an unread SCR", %{tmp_dir: root} do
    put_scr(root, "001-a.md", "# SCR\n\nCovers: tasks.md#14.1\n")
    put_scr(root, "002-b.md", "# SCR\n\nAffected tasks:\n- 1.2\n- 3.4\n")

    assert [%{kind: :scr, task: "14.1"}, %{kind: :scr_unread, level: :warning} = unread] =
             findings(root)

    assert unread.message =~ "scr/002-b.md"
  end

  test "a product header names tasks too", %{tmp_dir: root} do
    config(root, scr: [task_headers: ["Affected"]])
    put_scr(root, "001-a.md", "# SCR\n\nAffected: 3.4, 14.1\n")

    assert ["14.1", "3.4"] == root |> findings() |> Enum.map(& &1.task) |> Enum.sort()
  end
end
