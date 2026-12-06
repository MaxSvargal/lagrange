defmodule Lagrange.Loop.CliLocalBinTest do
  # guards: an answer or a turn started from a non-login shell, whose PATH
  # lacks the account's ~/.local/bin, still finds the agent CLI the
  # installer put there, and its sign-in check finds the same one
  use Lagrange.Loop.Case, async: true

  alias Lagrange.Loop.Agent.Cli

  @name "lagrange-loop-local-bin-cli"

  @stream """
  cat > /dev/null
  echo '{"type":"result","session_id":"s1","result":"done","structured_output":{"done":"x","fragile":"y","next":"z"}}'
  """

  defp installed!(home) do
    bin = Path.join([home, ".local", "bin"])
    File.mkdir_p!(bin)
    path = Path.join(bin, @name)

    File.write!(path, """
    #!/bin/sh
    if [ "$1" = auth ]; then echo '{"loggedIn":true}'; exit 0; fi
    #{@stream}
    """)

    File.chmod!(path, 0o755)
    path
  end

  defp request(cwd),
    do: %{
      prompt: "p",
      system: "s",
      settings: "{}",
      cwd: cwd,
      model: [model: "haiku"],
      resume: nil,
      schema: %{},
      env: [],
      on_call: fn _, _ -> :cont end
    }

  test "a CLI off PATH is found in the account's ~/.local/bin", %{dir: dir} do
    home = Path.join(dir, "home")
    path = installed!(home)
    refute System.find_executable(@name)

    assert Cli.locate(@name, home) == path
    assert Cli.locate(@name, Path.join(dir, "elsewhere")) == nil
    assert Cli.locate(Path.join(dir, @name), home) == nil
    assert Cli.locate(@name, nil) == nil
  end

  test "a turn and the sign-in check run the CLI from ~/.local/bin", %{dir: dir} do
    home = Path.join(dir, "home")
    installed!(home)

    assert {:ok, %{text: "done"}} = Cli.turn(request(dir), executable: @name, home: home)
    assert Cli.auth_status(executable: @name, home: home, egress: false) == :ok

    missing = Cli.missing(@name)
    assert {:error, ^missing} = Cli.turn(request(dir), executable: @name, home: dir)
    assert {:error, ^missing} = Cli.auth_status(executable: @name, home: dir)
  end
end
