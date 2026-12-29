defmodule Gatehouse.OpenSpec.HooksCheckTest do
  @moduledoc """
  `mix gatehouse.hooks.check` runs every `Bash` `PreToolUse` hook a session
  in the project would run, from the project's and the user's settings and
  the enabled plugins, over read-only commands, and names each hook that
  refuses one (`verification/FR-1052`). The fixture user's config directory
  installs this package as the `gatehouse-openspec` plugin, so its own hooks
  run as a session would run them.
  """
  use ExUnit.Case, async: true

  # protects: verification/FR-1052

  alias Gatehouse.OpenSpec.HooksCheck

  @package Path.expand("../../..", __DIR__)

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()
  # The corpus runs every hook as a bash process; on a loaded CI host one answer can take longer
  # than the product's 10 s bound and the whole corpus longer than ExUnit's minute. These tests
  # judge the verdicts, so they get a wide bound; the bound itself has its own test below.
  @moduletag timeout: 600_000
  @corpus_bound 120_000

  @refuser """
  #!/usr/bin/env bash
  if grep -q 'openspec/specs' ; then
    echo 'openspec/specs is protected' >&2
    exit 2
  fi
  exit 0
  """

  setup %{tmp_dir: dir} do
    root = Path.join(dir, "project")
    File.mkdir_p!(Path.join(root, "openspec/specs/verification"))
    File.write!(Path.join(root, "openspec/specs/verification/spec.md"), "# verification\n")
    File.write!(Path.join(root, ".gatehouse.exs"), ~s([readonly: ["openspec/specs/**"]]\n))

    config = Path.join(dir, "config")
    install!(config, "gatehouse-openspec@gatehouse", @package)

    json!(Path.join(config, "settings.json"), %{
      enabledPlugins: %{"gatehouse-openspec@gatehouse" => true}
    })

    {:ok, root: root, config: config}
  end

  defp json!(path, data) do
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, JSON.encode!(data))
  end

  defp install!(config, name, path) do
    file = Path.join(config, "plugins/installed_plugins.json")

    plugins =
      case File.read(file) do
        {:ok, text} -> JSON.decode!(text)["plugins"]
        {:error, _} -> %{}
      end

    json!(file, %{
      version: 2,
      plugins: Map.put(plugins, name, [%{scope: "user", installPath: path, version: "0.0.0"}])
    })
  end

  defp script!(path, text) do
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, text)
    File.chmod!(path, 0o755)
    path
  end

  defp bash_hook(command, matcher \\ "Bash"),
    do: %{PreToolUse: [%{matcher: matcher, hooks: [%{type: "command", command: command}]}]}

  defp check(ctx, opts \\ []),
    do:
      HooksCheck.run(
        ctx.root,
        Keyword.merge([config_dir: ctx.config, bound: @corpus_bound], opts)
      )

  @tag scenario: "verification/FR-1052/S1"
  test "verification/FR-1052/S1 the plugin's own hooks pass the corpus", ctx do
    assert {:ok, report} = check(ctx)

    assert Enum.any?(report.hooks, &(&1.source == "plugin gatehouse-openspec@gatehouse"))
    assert "cat openspec/specs/verification/spec.md" in report.inputs
    assert Enum.any?(report.inputs, &(&1 =~ "rm_"))

    text = HooksCheck.describe(report)
    for input <- report.inputs, do: assert(text =~ input)
  end

  @tag subject: "verification/FR-1052/person-gated"
  test "quoting a person-gated command passes and a hook that refuses it is named", ctx do
    File.write!(
      Path.join(ctx.root, ".gatehouse.exs"),
      "[extensions: [Gatehouse.OpenSpec], openspec: [person_gated: [~w(mix lagrange.loop accept)]]]\n"
    )

    Gatehouse.OpenSpec.PersonGate.export(ctx.root)
    quoted = [~s(echo "mix lagrange.loop accept"), "grep -rn 'mix lagrange.loop accept' docs"]

    assert {:ok, report} = check(ctx)
    assert quoted -- report.inputs == []

    refuser =
      script!(Path.join(ctx.root, ".claude/refuse.sh"), """
      #!/usr/bin/env bash
      if grep -q 'lagrange.loop accept'; then exit 2; fi
      """)

    json!(Path.join(ctx.root, ".claude/settings.json"), %{hooks: bash_hook(refuser)})
    assert {:error, findings} = check(ctx)
    assert Enum.map(findings, & &1.input) == quoted
  end

  @tag scenario: "verification/FR-1052/S2"
  test "verification/FR-1052/S2 a hook that reads command text", ctx do
    refuser = script!(Path.join(ctx.root, ".claude/refuse.sh"), @refuser)
    json!(Path.join(ctx.root, ".claude/settings.json"), %{hooks: bash_hook(refuser)})

    assert {:error, findings} = check(ctx)

    assert Enum.any?(findings, fn finding ->
             finding.source == Path.join(ctx.root, ".claude/settings.json") and
               finding.command == refuser and
               finding.input == "cat openspec/specs/verification/spec.md" and
               finding.reason =~ "openspec/specs is protected"
           end)

    text = Enum.map_join(findings, "\n", &HooksCheck.describe/1)
    assert text =~ refuser
    assert text =~ "cat openspec/specs/verification/spec.md"
  end

  test "a refusing hook in an enabled plugin is named with the plugin", ctx do
    plugin = Path.join(ctx.config, "plugins/cache/other")
    script!(Path.join(plugin, "scripts/refuse.sh"), @refuser)
    json!(Path.join(plugin, ".claude-plugin/plugin.json"), %{name: "other"})

    json!(
      Path.join(plugin, "hooks/hooks.json"),
      %{hooks: bash_hook("${CLAUDE_PLUGIN_ROOT}/scripts/refuse.sh")}
    )

    install!(ctx.config, "other@market", plugin)

    json!(Path.join(ctx.root, ".claude/settings.json"), %{
      enabledPlugins: %{"other@market" => true}
    })

    assert {:error, findings} = check(ctx)
    assert Enum.all?(findings, &(&1.source == "plugin other@market"))
    assert Enum.any?(findings, &(&1.input == "cat openspec/specs/verification/spec.md"))
  end

  test "a plugin disabled in the local project settings runs no hook", ctx do
    json!(Path.join(ctx.root, ".claude/settings.local.json"), %{
      enabledPlugins: %{"gatehouse-openspec@gatehouse" => false}
    })

    assert {:ok, %{hooks: []}} = check(ctx)
  end

  test "a hook in the user settings that denies through its JSON answer is named", ctx do
    deny =
      script!(Path.join(ctx.config, "deny.sh"), """
      #!/usr/bin/env bash
      jq -r .tool_input.command | grep -q 'rm_' && echo '{"hookSpecificOutput":{"hookEventName":"PreToolUse","permissionDecision":"deny","permissionDecisionReason":"rm is not allowed"}}'
      exit 0
      """)

    json!(Path.join(ctx.config, "settings.json"), %{hooks: bash_hook(deny, "Bash|Read")})

    assert {:error, [finding | _]} = check(ctx)
    assert finding.source == Path.join(ctx.config, "settings.json")
    assert finding.input =~ "rm_"
    assert finding.reason =~ "rm is not allowed"
  end

  test "a hook for another tool is not run", ctx do
    refuser = script!(Path.join(ctx.root, ".claude/refuse.sh"), @refuser)

    json!(Path.join(ctx.root, ".claude/settings.json"), %{hooks: bash_hook(refuser, "Write|Edit")})

    assert {:ok, report} = check(ctx)
    refute Enum.any?(report.hooks, &(&1.command == refuser))
  end

  test "a hook that answers past the bound is named and stopped", ctx do
    slow =
      script!(Path.join(ctx.root, ".claude/slow.sh"), """
      #!/usr/bin/env bash
      sleep 30
      """)

    json!(Path.join(ctx.root, ".claude/settings.json"), %{hooks: bash_hook(slow)})

    assert {:error, [finding | _]} = check(ctx, bound: 200)
    assert finding.command == slow
    assert finding.reason =~ "no answer within 200 ms"
  end
end
