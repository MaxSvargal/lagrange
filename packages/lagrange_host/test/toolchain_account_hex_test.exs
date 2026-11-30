# protects: each listed account's own mise Elixir install that lacks Hex or rebar gets both, as that account, an
# install holding both and a version link are left alone, and a second converge installs nothing (lgfollow-1129)
defmodule LagrangeHost.ToolchainAccountHexTest do
  use ExUnit.Case, async: true

  @moduletag :local_play
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  @pins Path.join(LagrangeHost.priv(), "ansible/tools.pin")

  @as ~S"""
  #!/bin/sh
  acct=$2
  shift 2
  exec env "HOME=$STUB_HOMES/$acct" "$@"
  """

  @mise ~S"""
  #!/bin/sh
  while [ "$1" != "--" ]; do shift; done
  shift
  exec "$@"
  """

  @mix ~S"""
  #!/bin/sh
  echo "mix $* $MIX_HOME" >> "$STUB_LOG"
  case "$1" in
    local.hex) mkdir -p "$MIX_HOME/archives/hex-2.2.1" ;;
    local.rebar) mkdir -p "$MIX_HOME/elixir/1-20-otp-29" && touch "$MIX_HOME/elixir/1-20-otp-29/rebar3" ;;
  esac
  exit 0
  """

  defp install(dir, acct, version) do
    path = Path.join([dir, "homes", acct, ".local/share/mise/installs/elixir", version])
    File.mkdir_p!(Path.join(path, "bin"))
    File.write!(Path.join(path, "bin/mix"), "")
    File.chmod!(Path.join(path, "bin/mix"), 0o755)
    path
  end

  defp converge(dir, accounts) do
    bin = Path.join(dir, "bin")
    File.mkdir_p!(bin)

    for {name, body} <- [{"lagrange-as", @as}, {"mise", @mise}, {"mix", @mix}] do
      File.write!(Path.join(bin, name), body)
      File.chmod!(Path.join(bin, name), 0o755)
    end

    File.touch!(Path.join(dir, "log"))

    File.write!(
      Path.join(dir, "play.yml"),
      JSON.encode!([
        %{
          hosts: "localhost",
          gather_facts: false,
          vars: %{
            "lagrange_toolchain_as" => Path.join(bin, "lagrange-as"),
            "lagrange_toolchain_hex_accounts" => accounts
          },
          tasks: [
            %{
              "ansible.builtin.include_role" => %{
                "name" => "toolchain",
                "tasks_from" => "hex.yml"
              }
            }
          ]
        }
      ])
    )

    [_, core] = Regex.run(~r/^ANSIBLE_CORE=(\S+)$/m, File.read!(@pins))

    LagrangeHost.LocalPlay.cmd(
      ~w(--from ansible-core==#{core} ansible-playbook -i localhost, -c local play.yml),
      cd: dir,
      stderr_to_stdout: true,
      env: [
        {"ANSIBLE_NOCOLOR", "1"},
        {"PYTHONDONTWRITEBYTECODE", "1"},
        {"ANSIBLE_ROLES_PATH", LagrangeHost.package_roles()},
        {"STUB_HOMES", Path.join(dir, "homes")},
        {"STUB_LOG", Path.join(dir, "log")},
        {"PATH", bin <> ":" <> System.get_env("PATH")}
      ]
    )
  end

  defp log(dir), do: dir |> Path.join("log") |> File.read!() |> String.split("\n", trim: true)

  test "an account's mise Elixir without Hex gets Hex and rebar, and a second converge installs nothing",
       %{tmp_dir: dir} do
    bare = install(dir, "dev2", "1.20.4-otp-29")
    held = install(dir, "dev1", "1.20.4-otp-29")
    File.mkdir_p!(Path.join(held, ".mix/archives/hex-2.2.1"))
    File.mkdir_p!(Path.join(held, ".mix/elixir/1-20-otp-29"))
    File.touch!(Path.join(held, ".mix/elixir/1-20-otp-29/rebar3"))
    File.ln_s!(bare, Path.join(Path.dirname(bare), "1.20"))

    assert {out, 0} = converge(dir, ["dev1", "dev2"])
    assert out =~ ~r/changed=1\b/, out
    assert File.dir?(Path.join(bare, ".mix/archives/hex-2.2.1")), out
    assert File.exists?(Path.join(bare, ".mix/elixir/1-20-otp-29/rebar3")), out

    assert log(dir) == [
             "mix local.hex --force --if-missing #{bare}/.mix",
             "mix local.rebar --force --if-missing #{bare}/.mix"
           ]

    assert {again, 0} = converge(dir, ["dev1", "dev2"])
    assert again =~ "changed=0", again
    assert length(log(dir)) == 2
  end
end
