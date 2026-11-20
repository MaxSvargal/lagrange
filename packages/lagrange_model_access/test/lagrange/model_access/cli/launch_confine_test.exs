defmodule Lagrange.ModelAccess.Cli.LaunchConfineTest do
  @moduledoc "A host program confined to one directory with no network (`platform/FR-133/S4`)."
  use ExUnit.Case, async: true

  alias Lagrange.ModelAccess.Cli.Launch

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @tag scenario: "platform/FR-133/S4"
  test "the launch names the command, the arguments, the directory and the env",
       %{tmp_dir: dir} do
    program = System.find_executable("true")

    assert {:ok, %{cmd: cmd, args: args, cd: cd, env: env}} = Launch.confine(program, ["x"], dir)
    assert is_binary(cmd)
    assert List.last(args) == "x"
    assert cd == dir
    assert is_list(env)
  end

  @tag subject: "Lagrange.ModelAccess.Cli.confine/3"
  test "a product reaches the same launch through the public Cli", %{tmp_dir: dir} do
    program = System.find_executable("true")

    assert Lagrange.ModelAccess.Cli.confine(program, ["x"], dir) ==
             Launch.confine(program, ["x"], dir)
  end

  @tag subject: "platform/FR-133/a-part-the-host-cannot-enforce-is-named"
  test "a part the host cannot enforce is named with its detail", %{tmp_dir: dir} do
    missing = Path.join(dir, "missing")

    assert {:error, {:cannot_enforce, :path_confinement, detail}} =
             Launch.confine(System.find_executable("true"), [], missing)

    assert detail =~ "missing"
  end

  @tag subject: "platform/FR-132/the-package-declares-the-libraries-it-encapsulates"
  test "the package declares the libraries it encapsulates" do
    assert Application.get_env(:lagrange_model_access, :lagrange_encapsulates) == [
             ExSandbox,
             AshSandbox
           ]
  end
end
