defmodule Ops.GroupKillGateTest do
  @moduledoc """
  procps-ng 4.0.4 `/usr/bin/kill -TERM -<pgid>` sends `kill(-1, SIGTERM)`:
  every process of the user ends, the developer's session with it. A
  process group is signalled only through `Gatehouse.Signal.group/2`, which
  runs the shell builtin. This fails the suite for any Elixir source that
  reaches a `kill` binary with a group target, names the binary by path,
  or runs `kill` through `:os.cmd`. The binary does the same with any
  negative target, `kill -9 -N` and `kill -s KILL -N` too (`testing/FR-1634`),
  so a target that is text read from a file or a command (`String.trim/1`)
  is refused: parse it and pass a checked integer.

  Only files git lists are read: tracked, or new and not ignored. A tree
  that an install drops into the checkout (the Ansible collections under
  `packages/lagrange_host/priv/ansible/.collections`) is gitignored and is
  not ours to police; walking the disk read it and failed the suite on the
  server only.

  The same holds outside Elixir: Ansible YAML, Jinja templates, systemd
  units and shell scripts. A `kill` there may signal a literal positive
  pid, `$MAINPID`, a shell variable that an earlier `[ "$v" -gt 0 ]` proved
  positive, or a Jinja expression whose task keeps `select('gt', 0)`. A
  negative, empty, command-substituted or unchecked target could reach
  `kill(-1)` and is refused, and so is `pkill` and `killall`, which match
  by name. Signal 0 sends nothing and passes. A `kill` behind `env`,
  `setsid`, `nice`, `timeout` or `stdbuf` is the binary and is scanned the
  same (`testing/FR-1634`).
  """
  # guards: packages/* and ops, no process group is signalled through a kill binary, only through Gatehouse.Signal
  # guards: packages/*/priv and every shell script, no kill takes a target that can be empty or negative
  use ExUnit.Case, async: true

  @moduletag closure: :tree

  @root Path.expand("../../..", __DIR__)
  @helper "packages/gatehouse/lib/gatehouse/signal.ex"

  # `System.cmd("kill", [...])` whose list holds `"--"`, a later element that
  # starts with `-` (a literal, an interpolation or a `"-" <>`), or a group
  # variable. The first element is the signal and may start with `-`.
  @kill_call ~r/System\.cmd\(\s*"kill"\s*,\s*\[(?<args>[^\]]*)\]/
  @group_arg ~r/"--"|,\s*"-|\b(group|groups|pgid|pgrp|gid)\b|String\.trim\(/
  @by_path ~r{"/(usr/)?bin/kill"}
  @os_cmd ~r/:os\.cmd\(\s*(~c)?['"]\s*kill\b/

  @source_patterns [
    "packages/*/{lib,test,test_kit,priv}/**/*.{ex,exs}",
    "ops/*.exs",
    "ops/{lib,test}/**/*.{ex,exs}"
  ]

  # The files git lists under `root`, never a walk of the disk: `git ls-files`
  # with the C locale skips what `.gitignore` keeps out of the checkout.
  defp listed(root, globs), do: Gatehouse.SourceRules.listed(root, globs, excluded: true)

  defp sources(root \\ @root) do
    for rel <- listed(root, @source_patterns),
        rel != @helper,
        rel != "ops/test/gates/group_kill_test.exs",
        do: rel
  end

  # Read raw, not through the one file server every test of the suite queues on.
  defp read!(path) do
    {:ok, text} = :file.read_file(path, [:raw])
    text
  end

  defp offends?(text) do
    group_call? =
      @kill_call
      |> Regex.scan(text, capture: ["args"])
      |> Enum.any?(fn [args] -> args =~ @group_arg and not (args =~ ~r/^\s*"-0"\s*,/) end)

    group_call? or text =~ @by_path or text =~ @os_cmd
  end

  # The checkout is listed once for the module, not once per test: each walk
  # of the tree costs a `git` listing and a filter over every path.
  setup_all do
    %{sources: sources(), scripts: script_sources()}
  end

  @tag scenario: "testing/FR-1634/S2"
  test "no source signals a process group except through Gatehouse.Signal", %{sources: sources} do
    offenders = for rel <- sources, offends?(read!(Path.join(@root, rel))), do: rel

    assert offenders == [],
           "signal a process group with Gatehouse.Signal.group/2, never a kill binary: #{inspect(offenders)}"
  end

  @tag scenario: "testing/FR-1634/S1"
  test "the gate sees each way to reach the kill binary with a group" do
    # The line that ended every dev1 process on 2026-11-07.
    assert offends?(~s|System.cmd("kill", ["-\#{signal}", group], stderr_to_stdout: true)|)
    assert offends?(~s|System.cmd("kill", ["-\#{signal}", "-\#{pid}"])|)
    assert offends?(~s|System.cmd("kill", ["-TERM", "--", "-" <> group])|)
    assert offends?(~s|System.cmd(\n  "kill",\n  ["-KILL", pgid])|)
    assert offends?(~s|System.cmd("/usr/bin/kill", ["-9", pid])|)
    assert offends?(~s|:os.cmd(~c"kill -TERM -\#{pid}")|)
    assert offends?(~s|:os.cmd('kill -9 \#{pid}')|)
    # testing/FR-1634: a pid file's text, which `kill` turns into kill(-1) when it reads "-N".
    assert offends?(~s|System.cmd("kill", ["-9", String.trim(pid)], stderr_to_stdout: true)|)
    assert offends?(~s|System.cmd("kill", [signal, String.trim(text)])|)
  end

  @tag scenario: "testing/FR-1634/S2"
  test "a signal to one pid passes" do
    refute offends?(~s|System.cmd("kill", ["-9", to_string(pid)], stderr_to_stdout: true)|)
    refute offends?(~s|System.cmd("kill", ["-0", os_pid])|)
    refute offends?(~s|System.cmd("kill", ["-" <> name, to_string(os_pid)])|)
    refute offends?(~s|System.cmd("kill", ["-9" \| Enum.map(pids, &Integer.to_string/1)])|)
    refute offends?(~s|Gatehouse.Signal.group(pgid, "TERM")|)
    refute offends?(~s|System.cmd("kill", ["-0", String.trim(pid)], stderr_to_stdout: true)|)
    refute offends?(~s|System.cmd("kill", ["-9", Integer.to_string(pid)])|)
  end

  # --- shell scripts, Ansible YAML, Jinja templates and systemd units ----------

  # Text outside the Elixir tree that can run a `kill`.
  @script_patterns [
    "packages/*/priv/**/*.{yml,yaml,j2,sh,bash,service,timer,conf,tmpl}",
    "packages/*/{scripts,bin,ci}/**/*.sh",
    "ops/**/*.sh",
    "ci/**/*.sh",
    "openspec/changes/**/*.sh",
    "examples/*/{priv,scripts,bin}/**/*.sh",
    ".githooks/*"
  ]
  @skipped_dirs ["/static/", "/node_modules/", "/deps/", "/_build/", "/tmp/"]

  defp script_sources(root \\ @root) do
    named = listed(root, @script_patterns)

    # An executable with no extension and a shell shebang, under a priv tree.
    shebang =
      for rel <- listed(root, "packages/*/priv/**"),
          Path.extname(rel) == "",
          shell_shebang?(Path.join(root, rel)),
          do: rel

    for rel <- Enum.uniq(named ++ shebang),
        not String.contains?("/" <> rel, @skipped_dirs),
        do: rel
  end

  defp shell_shebang?(path) do
    case File.open(path, [:read], &IO.binread(&1, 64)) do
      {:ok, <<"#!", rest::binary>>} -> rest =~ ~r/\b(ba|z|da)?sh\b/
      _ -> false
    end
  end

  defp kind(rel), do: if(Path.extname(rel) in [".yml", ".yaml"], do: :yaml, else: :shell)

  defp bin_re, do: "(?:/(?:usr/)?bin/)?(?:kill|pkill|killall)"

  # The `kill` commands of a text as `{line number, binary, arguments}`. The
  # arguments are masked: `$SUBST` stands for a command substitution and
  # `$JINJA` for a `{{ }}` expression.
  defp calls(text, kind) do
    lines = String.split(text, "\n")
    found = if kind == :yaml, do: yaml_calls(lines), else: shell_calls(lines)
    {lines, found}
  end

  defp shell_calls(lines) do
    for {line, n} <- Enum.with_index(lines, 1), call <- shell_line_calls(line), do: tag(n, call)
  end

  defp tag(n, {bin, args}), do: {n, bin, args}

  defp shell_line_calls(line) do
    line
    |> mask()
    |> String.split(~r/;|&&|\|\||\||&/)
    |> Enum.flat_map(&segment_call/1)
  end

  defp mask(line) do
    line
    |> String.replace(~r/\{#.*?#\}/, "")
    |> String.replace(~r/\{%.*?%\}/, "")
    |> String.replace(~r/\{\{.*?\}\}/, "$JINJA")
    |> String.replace(~r/(^|\s)#.*$/, "")
    |> String.replace(~r/\$\((?:[^()]|\([^()]*\))*\)/, "$SUBST")
    |> String.replace(~r/`[^`]*`/, "$SUBST")
    |> String.replace(~r/\$\{(\w+)\}/, "$\\1")
    |> String.replace(~r/\d*[<>]+&?\d*[^\s;|&)'"]*/, "")
  end

  # One simple command: only a `kill` in command position counts, so prose
  # that says "kill it" in a message does not.
  defp segment_call(segment) do
    lead =
      String.trim(~S"""
      (?:(?:[^\s()]+\(\)|[^\s()]*\)|if|while|until|then|do|else|elif|exec|sudo|nohup|xargs|time|command|env(?:\s+-u\s+\S+|\s+-i)*|setsid(?:\s+-\w+)*|nice(?:\s+-n\s*-?\d+|\s+-\d+)?|timeout(?:\s+-\S+)*\s+\d+[smhd]?|stdbuf(?:\s+-\S+)*|!|\(|\{|[A-Za-z_]+=\S*\s|Exec[A-Za-z]*=[-@+!:]*|trap\s+['"])\s*)*
      """)

    re =
      Regex.compile!(
        "^(?<prefix>[\\s@+!:-]*#{lead})(?<bin>#{bin_re()})(?=\\s|$)(?<rest>.*)$",
        "s"
      )

    case Regex.named_captures(re, segment) do
      %{"prefix" => prefix, "bin" => bin, "rest" => rest} ->
        # Inside `trap '...'` the single quote closes the command.
        quoted? = rem(length(String.split(prefix, "'")) - 1, 2) == 1
        rest = if quoted?, do: hd(String.split(rest, "'")), else: rest
        rest = hd(String.split(rest, ~r/[)}]/))
        [{bin, rest |> String.split() |> Enum.map(&unquote_token/1)}]

      _ ->
        []
    end
  end

  defp unquote_token(token), do: token |> String.trim("\"") |> String.trim("'")

  # Ansible: the command a task runs, whichever way the YAML spells it.
  @command_key ~r/^(?<lead>\s*(?:-\s+)?)(?:[a-z_]+\.)*(?<key>command|cmd|shell|raw|script|content|stdin):\s*(?<value>.*)$/
  @argv_key ~r/^\s*(?:-\s+)?argv:\s*(?<value>.*)$/
  @argv_kill ~r/\[\s*['"]?(?<bin>(?:\/(?:usr\/)?bin\/)?(?:kill|pkill|killall))['"]?\s*(?<elems>[^\]]*)\]\s*(?<plus>\+.*)?/

  defp yaml_calls(lines) do
    {found, _block} =
      lines
      |> Enum.with_index(1)
      |> Enum.reduce({[], nil}, fn {line, n}, {acc, block} ->
        in_block? = block != nil and (String.trim(line) == "" or indent(line) > block)

        if in_block? do
          {acc ++ at_line(n, shell_line_calls(line)), block}
        else
          yaml_line(String.replace(line, ~r/(^|\s)#.*$/, ""), n, lines, acc)
        end
      end)

    found
  end

  defp indent(line), do: String.length(line) - String.length(String.trim_leading(line))

  defp at_line(n, calls), do: Enum.map(calls, &tag(n, &1))

  defp yaml_line(code, n, lines, acc) do
    cond do
      m = Regex.named_captures(@command_key, code) ->
        value = String.trim(m["value"])

        if value =~ ~r/^[|>][+-]?\d*$/ do
          {acc, String.length(m["lead"])}
        else
          {acc ++ at_line(n, shell_line_calls(unwrap(value))), nil}
        end

      m = Regex.named_captures(@argv_key, code) ->
        value = String.trim(m["value"])

        found =
          if value == "", do: argv_item_calls(lines, n), else: argv_flow_calls(n, unwrap(value))

        {acc ++ found, nil}

      true ->
        {acc, nil}
    end
  end

  defp unwrap(value), do: Regex.replace(~r/^(["'])(.*)\1$/, value, "\\2")

  # `argv: ["kill", "-TERM", "{{ pid }}"]` and `argv: "{{ ['kill'] + pids }}"`.
  defp argv_flow_calls(n, value) do
    case Regex.named_captures(@argv_kill, value) do
      %{"bin" => bin, "elems" => elems, "plus" => plus} ->
        given = elems |> String.split(",") |> Enum.map(&String.trim/1) |> Enum.reject(&(&1 == ""))
        args = Enum.map(given, &(&1 |> mask() |> unquote_token()))
        [{n, bin, if(plus == "", do: args, else: args ++ ["$JINJA"])}]

      _ ->
        []
    end
  end

  # `argv:` followed by one `- item` per line.
  defp argv_item_calls(lines, n) do
    items =
      lines
      |> Enum.drop(n)
      |> Enum.take_while(&(&1 =~ ~r/^\s*-\s+\S/))
      |> Enum.map(fn line ->
        line |> String.replace(~r/^\s*-\s+/, "") |> mask() |> unquote_token()
      end)

    case items do
      [first | args] ->
        if first =~ Regex.compile!("^#{bin_re()}$"), do: [{n + 1, first, args}], else: []

      [] ->
        []
    end
  end

  # What the gate refuses, as a reason, or nil when the call is safe.
  defp refusal(bin, args, ctx) do
    if Path.basename(bin) in ["pkill", "killall"] do
      "#{bin} matches by name and signals more than a pid"
    else
      case targets(args) do
        :sends_nothing -> nil
        [] -> "no target"
        targets -> Enum.find_value(targets, &target_refusal(&1, ctx))
      end
    end
  end

  # Signal 0 and the list options send nothing.
  defp targets(["-0" | _]), do: :sends_nothing
  defp targets([flag, "0" | _]) when flag in ["-s", "-n", "--signal"], do: :sends_nothing

  defp targets([flag | _]) when flag in ["-l", "-L", "-t", "--list", "--table"],
    do: :sends_nothing

  defp targets([flag, _signal | rest]) when flag in ["-s", "-n", "--signal"],
    do: skip_dashes(rest)

  defp targets(["--" | rest]), do: rest
  defp targets(["-" <> _signal | rest]), do: skip_dashes(rest)
  defp targets(all), do: all

  defp skip_dashes(["--" | rest]), do: rest
  defp skip_dashes(rest), do: rest

  defp target_refusal(target, ctx) do
    cond do
      target =~ ~r/^[1-9][0-9]*$/ ->
        nil

      target == "$MAINPID" ->
        nil

      target == "$JINJA" ->
        if ctx.jinja_ok?, do: nil, else: "a templated target whose task keeps no select('gt', 0)"

      target == "$SUBST" ->
        "a command substitution can print nothing or a negative number"

      String.starts_with?(target, "-") ->
        "target #{target} is a group, and kill -1 is every process"

      m = Regex.run(~r/^\$([A-Za-z_][A-Za-z0-9_]*)$/, target) ->
        [_, name] = m

        if positive?(name, ctx.before),
          do: nil,
          else: "$#{name} is not proved positive; test [ \"$#{name}\" -gt 0 ] first"

      true ->
        "target #{target} is not a literal positive pid"
    end
  end

  defp positive?(name, before) do
    Regex.match?(
      ~r/(?:\[\[?|\(\()\s*"?\$?\{?#{name}\}?"?\s*(?:-gt\s*0|-ge\s*1|>\s*0|>=\s*1)\b/,
      before
    )
  end

  # The findings of one file as `{line number, line, reason}`.
  defp findings(text, kind) do
    {lines, found} = calls(text, kind)

    for {n, bin, args} <- found,
        reason = refusal(bin, args, context(lines, n, kind)),
        do: {n, lines |> Enum.at(n - 1) |> String.trim(), reason}
  end

  # What proves a target positive: the lines up to the call, and for a
  # `{{ }}` target the task (YAML) or the file (a template) that holds it.
  defp context(lines, n, kind) do
    scope =
      case kind do
        :yaml ->
          start =
            lines |> Enum.take(n) |> Enum.reverse() |> Enum.find_index(&(&1 =~ ~r/^\s*-\s+name:/))

          start = if start, do: n - 1 - start, else: 0
          stop = lines |> Enum.drop(n) |> Enum.find_index(&(&1 =~ ~r/^\s*-\s+name:/))

          lines
          |> Enum.drop(start)
          |> Enum.take(if stop, do: n - start + stop, else: length(lines))

        :shell ->
          lines
      end

    %{
      before: lines |> Enum.take(n) |> Enum.join("\n"),
      jinja_ok?: scope |> Enum.join("\n") =~ ~r/select\(\s*['"]gt['"]\s*,\s*0\s*\)/
    }
  end

  defp unsafe(text, kind), do: findings(text, kind)

  @tag scenario: "testing/FR-1634/S2"
  test "no script, playbook or template signals a target that can be empty or negative", %{
    scripts: scripts
  } do
    offenders =
      for rel <- scripts,
          {n, line, why} <- findings(read!(Path.join(@root, rel)), kind(rel)),
          do: "#{rel}:#{n}: #{why}: #{line}"

    assert offenders == [],
           "signal one literal positive pid, $MAINPID or a variable tested with [ \"$v\" -gt 0 ]:\n" <>
             Enum.join(offenders, "\n")
  end

  @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
  test "a file git ignores or has not seen is not scanned, a tracked one is", %{tmp_dir: dir} do
    bad = "kill $(cat x)\n"
    ex_bad = ~s|System.cmd("kill", ["-TERM", "--", group])\n|

    tracked = %{
      "packages/p/priv/ansible/roles/r/tasks/main.yml" =>
        "- name: a\n  ansible.builtin.shell: #{bad}",
      "packages/p/priv/run.sh" => bad,
      "packages/p/priv/bin/stop" => "#!/bin/sh\n#{bad}",
      "packages/p/lib/p.ex" => ex_bad
    }

    # The shape of the server failure: an install drops a third-party tree
    # that `.gitignore` keeps out of the checkout.
    ignored = %{
      "packages/p/priv/ansible/.collections/ansible_collections/c/g/tests/run.sh" => bad,
      "packages/p/priv/ansible/.collections/ansible_collections/c/g/plugins/x.ex" => ex_bad,
      "packages/p/lib/gen.ex" => ex_bad
    }

    File.write!(
      Path.join(dir, ".gitignore"),
      "/packages/p/priv/ansible/.collections*/\n/packages/p/lib/gen.ex\n"
    )

    for {rel, text} <- Map.merge(tracked, ignored) do
      path = Path.join(dir, rel)
      File.mkdir_p!(Path.dirname(path))
      File.write!(path, text)
    end

    File.chmod!(Path.join(dir, "packages/p/priv/bin/stop"), 0o775)

    git = fn args -> {_, 0} = System.cmd("git", args, cd: dir, stderr_to_stdout: true) end
    git.(~w(init -b main -q))
    git.(["add", "-f", "--"] ++ Map.keys(tracked))

    scripts = script_sources(dir)
    elixir = sources(dir)

    assert Enum.sort(scripts) ==
             Enum.sort(~w(
               packages/p/priv/ansible/roles/r/tasks/main.yml
               packages/p/priv/bin/stop
               packages/p/priv/run.sh
             ))

    assert elixir == ["packages/p/lib/p.ex"]

    # And what is listed is refused: the guard still bites on a tracked file.
    assert Enum.all?(scripts, fn rel ->
             findings(File.read!(Path.join(dir, rel)), kind(rel)) != []
           end)

    assert offends?(File.read!(Path.join(dir, "packages/p/lib/p.ex")))
  end

  test "the scan reaches the Ansible roles, the unit templates and the scenario scripts", %{
    scripts: sources
  } do
    for rel <- [
          "packages/lagrange_host/priv/ansible/roles/platform/tasks/release_env.yml",
          "packages/lagrange_host/priv/ansible/roles/platform/templates/product.service.j2",
          "packages/lagrange_host/priv/molecule/backups-scenario.sh",
          "packages/gatehouse_openspec/priv/claude_plugin/scripts/session-start.sh"
        ] do
      assert rel in sources, "#{rel} is outside the signal scan"
    end
  end

  @tag scenario: "testing/FR-1634/S1"
  test "the scan sees an unsafe kill in every shape a script, playbook or template spells" do
    shell = [
      "/usr/bin/kill -TERM -$pgid",
      "kill -9 -1",
      "kill -TERM -- -1",
      "kill \"$(cat /tmp/app.pid)\"",
      "kill `cat /tmp/app.pid`",
      "kill \"$pid\"",
      "kill -TERM \"$pid\" 2>/dev/null || true",
      "kill -KILL $(jobs -p)",
      "kill",
      "kill -TERM",
      "kill 0",
      "kill -s TERM -1234",
      "pkill -f beam",
      "killall beam.smp",
      "trap 'kill \"$child\"' EXIT",
      "ExecStop=/bin/kill -TERM $WORKERPID",
      "ExecStop=/bin/kill -TERM {{ pid }}",
      "if [ -n \"$holder\" ] && kill \"$holder\"; then exit 0; fi",
      # testing/FR-1634: the binary behind a wrapper, as the lane gate's stray sweep ran it.
      "env kill -s KILL \"$vpid\"",
      "env -u LC_ALL kill -9 -$pgid",
      "setsid kill -9 \"$pid\"",
      "nice -n 19 kill -TERM $x",
      "timeout 5 kill -9 \"$(cat /tmp/app.pid)\"",
      "stdbuf -oL kill -9 -1"
    ]

    for line <- shell do
      assert unsafe(line, :shell) != [], "the scan misses: #{line}"
    end

    yaml = [
      "- name: x\n  ansible.builtin.command: kill -TERM -{{ pgid }}",
      "- name: x\n  ansible.builtin.shell: /usr/bin/kill -9 {{ pid }}",
      "- name: x\n  ansible.builtin.command:\n    cmd: kill {{ pid }}",
      "- name: x\n  ansible.builtin.shell: |\n    set -e\n    kill -9 -1",
      "- name: x\n  ansible.builtin.copy:\n    content: |\n      #!/bin/sh\n      kill \"$(cat /run/app.pid)\"",
      "- name: x\n  ansible.builtin.command:\n    argv: \"{{ ['kill'] + pids | list }}\"",
      "- name: x\n  ansible.builtin.command:\n    argv: [\"kill\", \"-TERM\", \"-{{ pgid }}\"]",
      "- name: x\n  ansible.builtin.command:\n    argv:\n      - /bin/kill\n      - -9\n      - \"-1\"",
      "- name: x\n  ansible.builtin.command: pkill -f epmd"
    ]

    for task <- yaml do
      assert unsafe(task, :yaml) != [], "the scan misses: #{task}"
    end
  end

  @tag scenario: "testing/FR-1634/S2"
  test "the scan passes a kill of one literal pid, $MAINPID or a checked variable" do
    shell = [
      "ExecStop=/bin/kill -TERM $MAINPID",
      "ExecReload=/bin/kill -HUP ${MAINPID}",
      "kill 1234",
      "kill -TERM 42",
      "kill -s KILL 42",
      "kill -0 \"$pid\" 2>/dev/null",
      "kill -0 \"$(cat /tmp/app.pid)\"",
      "while kill -0 \"$pid\" 2>/dev/null && [ \"$SECONDS\" -lt 9 ]; do sleep 0.2; done",
      "kill -l",
      "echo \"run kill -TERM <pid> by hand\"",
      "# kill -9 -1 would end the session",
      "    {# kill \"$x\" #}",
      "pid=$(cat /tmp/app.pid)\n[ \"$pid\" -gt 0 ] || exit 1\nkill \"$pid\"",
      "if [[ $child -ge 1 ]]; then kill -TERM ${child}; fi",
      "((worker > 0)) && kill \"$worker\"",
      "trap '[ \"$qemu\" -gt 0 ] && kill \"$qemu\" 2>/dev/null || true' EXIT",
      "env kill -s TERM 42",
      "[ \"$vpid\" -gt 0 ] || continue\nenv kill -s KILL \"$vpid\"",
      "echo \"env kill is the procps binary\""
    ]

    for text <- shell do
      assert unsafe(text, :shell) == [], "the scan refuses: #{text}"
    end

    yaml = [
      "- name: x\n  ansible.builtin.command: kill -TERM 77",
      "- name: x\n  ansible.builtin.command: kill -0 {{ pid }}",
      "- name: x\n  ansible.builtin.assert:\n    fail_msg: \"then kill it: {{ out }}\"",
      "- name: x\n  ansible.builtin.command:\n    argv: \"{{ ['kill'] + pids | map('int') | select('gt', 0) | map('string') | list }}\"",
      "- name: x\n  vars:\n    pids: \"{{ found | map('int') | select('gt', 0) | list }}\"\n  ansible.builtin.command:\n    argv: \"{{ ['kill'] + pids }}\"",
      "- name: x\n  ansible.builtin.command:\n    argv: [\"kill\", \"-TERM\", \"4242\"]"
    ]

    for task <- yaml do
      assert unsafe(task, :yaml) == [], "the scan refuses: #{task}"
    end
  end

  test "a check on one variable does not clear another, nor one in a later line" do
    assert unsafe("[ \"$a\" -gt 0 ] && kill \"$b\"", :shell) != []
    assert unsafe("kill \"$a\"\n[ \"$a\" -gt 0 ]", :shell) != []
    assert unsafe("[ \"$a\" -ge 0 ] && kill \"$a\"", :shell) != []

    two =
      "- name: first\n  ansible.builtin.debug:\n    msg: \"{{ x | select('gt', 0) | list }}\"\n- name: second\n  ansible.builtin.command: kill {{ pid }}"

    assert unsafe(two, :yaml) != []
  end
end
