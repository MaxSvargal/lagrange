defmodule Gatehouse.GatesFixTest do
  # Sync: it points Gatehouse at a project of its own.
  use ExUnit.Case, async: false

  alias Gatehouse.Gates

  @moduletag :tmp_dir

  defmodule Broken do
    def steps(:precommit),
      do: [
        %Gatehouse.Step{
          name: "broken",
          run: fn _argv -> Mix.raise("broken") end,
          fix: {:run, Application.get_env(:gatehouse, :fix_under_test)}
        }
      ]
  end

  setup %{tmp_dir: dir} do
    Mix.shell(Mix.Shell.Process)
    Application.put_env(:gatehouse, :root, dir)

    on_exit(fn ->
      Mix.shell(Mix.Shell.IO)
      Application.delete_env(:gatehouse, :root)
      Application.delete_env(:gatehouse, :fix_under_test)
    end)
  end

  @tag subject: "verification/FR-911/S1"
  test "verification/FR-911/S1 mix gatehouse.fix raises naming the fix that failed" do
    Application.put_env(:gatehouse, :fix_under_test, "exit 3")

    assert_raise Mix.Error, ~r/fix: these failed:\n  exit 3/, fn ->
      Gates.fix([], gates: Broken)
    end
  end

  @tag subject: "verification/FR-911/S2"
  test "verification/FR-911/S2 mix gatehouse.fix returns when every fix succeeds", %{tmp_dir: dir} do
    Application.put_env(:gatehouse, :fix_under_test, "touch #{dir}/fixed")

    assert Gates.fix([], gates: Broken) == :ok
    assert File.exists?(Path.join(dir, "fixed"))
  end
end
