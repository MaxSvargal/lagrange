defmodule Gatehouse.TempPathTest do
  # guards: gates/FR-1580 two VMs of one host that take the same temporary
  # name, so the second fails on, or overwrites, the first one's file.
  use ExUnit.Case, async: true

  alias Gatehouse.TempPath

  test "a name holds the OS pid and differs at each call" do
    names = for _ <- 1..100, do: TempPath.path("gatehouse-handback")
    assert length(Enum.uniq(names)) == 100
    assert Enum.all?(names, &(Path.basename(&1) =~ ~r/^gatehouse-handback-#{System.pid()}-\d+$/))
    assert String.ends_with?(TempPath.path("a", ".json"), ".json")
  end

  test "what the function left is removed, also when it raises" do
    path =
      TempPath.with_path("temp-path-test", fn path ->
        File.mkdir_p!(Path.join(path, "sub"))
        path
      end)

    refute File.exists?(path)

    assert_raise RuntimeError, fn ->
      TempPath.with_path("temp-path-test", ".txt", fn path ->
        send(self(), {:path, path})
        File.write!(path, "x")
        raise "stop"
      end)
    end

    assert_received {:path, path}
    refute File.exists?(path)
  end
end
