defmodule Lagrange.ModelAccess.Cli.RemoteLaunchTest do
  @moduledoc """
  An agent turn for a workspace homed on a remote gateway runs there
  (`sandbox/FR-1560`): the harness is started through the gateway's workspace
  service with the workspace as its working directory, its instruction reaches
  it on the live input, its events come back over the link, and the credential
  it carries is written nowhere.

  The gateway is a workspace service on a temp directory; the harness is a
  script that plays the stream-JSON protocol, as in the interrupt tests.
  """
  # Sync: node_global -- the fixture homes resolve through node-wide persistent terms
  use ExUnit.Case, async: false
  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  @moduletag :capture_log

  import Lagrange.ModelAccess.TestSupport.Config, only: [put_config: 2]

  alias Lagrange.ModelAccess.Backend.DelegatedCli
  alias Lagrange.ModelAccess.Cli
  alias Lagrange.Storage.Backend
  alias Lagrange.Storage.Backend.Service
  alias Lagrange.Storage.Filesystem

  @token "tok-remote-9f3a1c"

  defmodule Transport do
    @moduledoc false
    def socket({path, observer}) do
      send(observer, {:connected, path})
      {:ok, path}
    end
  end

  defmodule Homes do
    @moduledoc false
    def home(key) do
      case :persistent_term.get({__MODULE__, key}, nil) do
        nil -> nil
        ref -> {:gateway, Lagrange.ModelAccess.Cli.RemoteLaunchTest.Transport, ref}
      end
    end
  end

  setup %{tmp_dir: tmp_dir} do
    root = Path.join(tmp_dir, "tenants")

    LagrangeTestKit.Config.with_config(:lagrange_storage, %{
      Filesystem => [root: root],
      Backend => [homes: Homes]
    })

    workspace = Path.join([root, "acme", "workspaces", "prod"])
    File.mkdir_p!(workspace)

    socket = Path.join(System.tmp_dir!(), "lgr-#{System.unique_integer([:positive])}.sock")
    start_supervised!({Service, socket: socket, tenants_root: root})
    on_exit(fn -> File.rm(socket) end)
    key = Backend.workspace_key(workspace)
    :persistent_term.put({Homes, key}, {socket, self()})
    on_exit(fn -> :persistent_term.erase({Homes, key}) end)

    cli = Path.join(tmp_dir, "fake-cli")
    File.write!(cli, "#!/bin/sh\n" <> script())
    File.chmod!(cli, 0o755)
    put_config(DelegatedCli, command: cli)

    {:ok, workspace: workspace, storage_path: Path.join(workspace, "run")}
  end

  defp script do
    ~S"""
    case " $* " in *" --input-format stream-json "*) ;; *) echo "no stream-json" >&2; exit 9;; esac
    IFS= read -r first || exit 9
    case "$first" in *'"user"'*REMOTE-MARKER*) ;; *) echo "no instruction on stdin" >&2; exit 9;; esac
    printf '%s\n' '{"type":"system","subtype":"init","claude_code_version":"2.1.280","apiKeySource":"ANTHROPIC_API_KEY","model":"claude-sonnet-4-5-20250929","session_id":"s-1"}'
    printf '{"type":"result","subtype":"success","is_error":false,"result":"cwd=%s tokenlen=%s home=%s","usage":{"input_tokens":1,"output_tokens":1},"total_cost_usd":0.0,"session_id":"s-1","uuid":"u-1"}\n' "$(pwd)" "${#CLAUDE_CODE_OAUTH_TOKEN}" "$HOME"
    while IFS= read -r line; do :; done
    exit 0
    """
  end

  defp paths(ctx), do: %{storage_path: ctx.storage_path, cwd: ctx.workspace}

  defp invoke(ctx) do
    Cli.invoke("REMOTE-MARKER write a greeting", paths(ctx),
      deadline_ms: 20_000,
      env: [{"CLAUDE_CODE_OAUTH_TOKEN", @token}]
    )
  end

  @tag scenario: "sandbox/FR-1560/S1"
  test "an agent turn runs at the home with the workspace as its working directory", ctx do
    assert {:ok, %{text: text}} = invoke(ctx)

    assert_received {:connected, _socket}
    assert text =~ "cwd=" <> ctx.workspace
    assert text =~ "tokenlen=#{byte_size(@token)}"
    assert text =~ "home=" <> Path.join(ctx.storage_path, ".agent-home")
  end

  @tag scenario: "sandbox/FR-1560/S2"
  test "the credential is stored in no file after the turn", ctx do
    assert {:ok, %{text: _text}} = invoke(ctx)

    files = Path.wildcard(Path.join(ctx.tmp_dir, "**/*"), match_dot: true)
    assert for(f <- files, File.regular?(f), File.read!(f) =~ @token, do: f) == []
  end
end
