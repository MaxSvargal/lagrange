# protects: the toolchain role installs every tool of the pin file, a tool whose backend names its directory otherwise included, builds a tool's runtime before the tool that needs it, and does not install what mise already holds (deployment/FR-248/S2)
defmodule LagrangeHost.ToolchainBackendsTest do
  use ExUnit.Case, async: false

  @moduletag :tmp_dir

  @pins Path.join(LagrangeHost.priv(), "ansible/tools.pin")
  @templates Path.join(LagrangeHost.package_roles(), "toolchain/templates")

  # A mise that keeps each install under a directory named the way a real one
  # names it: a backend prefix and its slashes become dashes. An npm tool
  # fails to install while the node it runs on is absent.
  @mise """
  #!/bin/sh
  state="$STUB_STATE"
  dir() { printf '%s/installs/%s/%s' "$state" "$(printf '%s' "${1%@*}" | tr -c 'A-Za-z0-9.' '-')" "${1##*@}"; }
  case "$1" in
    where)
      if [ -d "$(dir "$2")" ]; then dir "$2"; echo; else echo "not installed: $2" >&2; exit 1; fi ;;
    install)
      case "$2" in
        npm:*) [ -d "$state/installs/node" ] || { echo "npm needs node, which is not installed" >&2; exit 1; } ;;
      esac
      mkdir -p "$(dir "$2")" && echo "$2" >> "$state/log" ;;
    *) exit 64 ;;
  esac
  """

  defp stub(dir) do
    bin = Path.join(dir, "bin")
    File.mkdir_p!(bin)
    File.write!(Path.join(bin, "mise"), @mise)
    File.chmod!(Path.join(bin, "mise"), 0o755)
    File.mkdir_p!(Path.join(dir, "state"))
    {bin, Path.join(dir, "state")}
  end

  defp converge(dir, tools, extra \\ []) do
    {bin, state} = stub(dir)

    pins =
      Map.new(tools, fn tool ->
        {tool, if(String.starts_with?(tool, "npm:"), do: "1.11.0", else: "22.1.0")}
      end)

    File.write!(
      Path.join(dir, "play.yml"),
      JSON.encode!([
        %{
          hosts: "localhost",
          gather_facts: false,
          vars: %{
            "lagrange_toolchain_tools" => tools,
            "lagrange_toolchain_pins" => pins,
            "lagrange_mise_data" => Path.join(dir, "data"),
            "lagrange_mise_config" => Path.join(dir, "mise.toml")
          },
          tasks: [
            %{
              "ansible.builtin.include_role" => %{
                "name" => "toolchain",
                "tasks_from" => "install.yml"
              }
            }
          ]
        }
      ])
    )

    [_, core] = Regex.run(~r/^ANSIBLE_CORE=(\S+)$/m, File.read!(@pins))

    LagrangeHost.LocalPlay.cmd(
      ~w(--from ansible-core==#{core} ansible-playbook -i localhost, -c local play.yml) ++ extra,
      cd: dir,
      stderr_to_stdout: true,
      env: [
        {"ANSIBLE_NOCOLOR", "1"},
        {"PYTHONDONTWRITEBYTECODE", "1"},
        {"ANSIBLE_ROLES_PATH", LagrangeHost.package_roles()},
        {"STUB_STATE", state},
        {"PATH", bin <> ":" <> System.get_env("PATH")}
      ]
    )
    |> then(fn {out, status} -> {out, status, state} end)
  end

  defp installed(state),
    do:
      state
      |> Path.join("log")
      |> File.read()
      |> then(fn
        {:ok, s} -> String.split(s, "\n", trim: true)
        _ -> []
      end)

  describe "deployment/FR-248/S2" do
    @describetag scenario: "deployment/FR-248/S2"

    test "an npm tool listed before node installs after it, and a second converge installs nothing",
         %{tmp_dir: dir} do
      tools = ["npm:@fission-ai/openspec", "node"]

      {out, 0, state} = converge(dir, tools)
      assert installed(state) == ["node@22.1.0", "npm:@fission-ai/openspec@1.11.0"], out

      {out, 0, state} = converge(dir, tools)
      assert installed(state) == ["node@22.1.0", "npm:@fission-ai/openspec@1.11.0"], out
      assert out =~ "changed=0", out
    end

    test "a tool mise does not hold after its install fails the converge", %{tmp_dir: dir} do
      {out, status, _} = converge(dir, ["npm:@fission-ai/openspec"])

      assert status != 0
      assert out =~ "npm needs node", out
    end
  end

  describe "the config mise reads" do
    test "every tool is a key a TOML reader accepts, whatever the backend prefix", %{tmp_dir: dir} do
      tools = ["erlang", "npm:@fission-ai/openspec", "ubi:cli/cli"]

      File.write!(
        Path.join(dir, "play.yml"),
        JSON.encode!([
          %{
            hosts: "localhost",
            gather_facts: false,
            vars: %{
              "lagrange_toolchain_tools" => tools,
              "lagrange_toolchain_pins" => Map.new(tools, &{&1, "1.2.3"})
            },
            tasks: [
              %{
                "ansible.builtin.template" => %{
                  "src" => Path.join(@templates, "mise.toml.j2"),
                  "dest" => Path.join(dir, "mise.toml")
                }
              }
            ]
          }
        ])
      )

      [_, core] = Regex.run(~r/^ANSIBLE_CORE=(\S+)$/m, File.read!(@pins))

      {out, 0} =
        LagrangeHost.LocalPlay.cmd(
          ~w(--from ansible-core==#{core} ansible-playbook -i localhost, -c local play.yml),
          cd: dir,
          stderr_to_stdout: true,
          env: [{"ANSIBLE_NOCOLOR", "1"}, {"PYTHONDONTWRITEBYTECODE", "1"}]
        )

      assert out =~ "changed=1"

      {json, 0} =
        System.cmd("python3", [
          "-I",
          "-c",
          "import json,sys,tomllib; print(json.dumps(tomllib.load(open(sys.argv[1],'rb'))['tools']))",
          Path.join(dir, "mise.toml")
        ])

      assert JSON.decode!(json) == Map.new(tools, &{&1, "1.2.3"})
    end
  end
end
