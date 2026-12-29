defmodule Gatehouse.SourceRules.Shell do
  @moduledoc """
  Shell idioms shellcheck does not flag: an early-exit grep under `pipefail`,
  `stat -f` probed first, and bash 4 in operator scripts (`deployment/FR-084`),
  and the two ways a host script names an account instead of reading the map:
  a raw switch (`setpriv`, `sudo -u`, `runuser -u`, `deployment/FR-076`) and a
  literal account name (`deployment/FR-075`). Also a tree copy past the clone
  script (`testing/FR-2058`).

  The scripts each rule covers are the project's, under `shell:` in
  `.gatehouse.exs`: `operator:` for the scripts the bash 3.2 rule covers and
  `scripts:` for others; the first two rules cover both. `accounts:` lists the
  scripts and Ansible task files the two account rules cover. `account_names:`
  lists the names the literal rule refuses. An unset list covers nothing.
  """
  @moduledoc tier: :public

  @behaviour Gatehouse.SourceRules

  import Gatehouse.SourceRules

  @pipefail ~r/^\s*set\s+-[a-z]*o\s+pipefail/m
  @early_grep ~r/\|\s*grep(?:\s+-[A-Za-z]+)*?\s+-[A-Za-z]*[qm]/
  @stat_format ~r/stat\s+-f\s+.?%/
  @stat_probed ~r/stat\s+-c\s+.?%.*stat\s+-f/
  @bash4 ~r/(?:declare\s+-[a-zA-Z]*A|local\s+-[a-zA-Z]*A|\bmapfile\b|\breadarray\b|\$\{[A-Za-z_][A-Za-z0-9_]*(?:\[[^\]]*\])?(?:,,?|\^\^?)\})/

  @raw_switch ~r/(?:\bsetpriv\b[^\n]*--reuid(?:=|\s+)(?!\d)|\bsudo\b(?:\s+-[A-Za-z-]+)*?\s+(?:-[A-Za-z]*u\b|--user\b)|\brunuser\b(?:\s+-[A-Za-z-]+)*?\s+-u\s+(?!postgres\b|nobody\b))/

  @clone_script "packages/gatehouse/priv/bin/gatehouse-clone-tree"
  @shell_globs ["**/*.sh", "**/priv/bin/*"]
  @elixir_globs ["**/*.{ex,exs}"]
  @tree_copy "copy `deps` and `_build` with `Gatehouse.Tree.clone/2` or `#{@clone_script}`, which keep mtimes"
  @tree_name ~r{(?<![\w.-])(?:_build|deps)(?![\w.-])}
  @cp_command ~r/(?<![\w.-])cp\s[^;&|]*/
  @recursive ~r/(?:\A|\s)-[A-Za-z]*[rR]/

  @impl true
  def rules do
    [
      configured(
        "pipefail_early_grep",
        [:scripts, :operator],
        &early_grep/1,
        "`| grep -q` or `-m` under pipefail fails on SIGPIPE when it matches; use `| grep PAT >/dev/null`"
      ),
      configured(
        "stat_gnu_first",
        [:scripts, :operator],
        &stat_bsd_first/1,
        "`stat -f '%...'` on GNU prints a filesystem report; probe `stat -c` first"
      ),
      configured(
        "bash3_operator_scripts",
        [:operator],
        code_lines(&Regex.match?(@bash4, &1)),
        "bash 4 only; macOS runs /bin/bash 3.2"
      ),
      configured(
        "raw_account_switch",
        [:accounts],
        code_lines(&Regex.match?(@raw_switch, &1)),
        "switch accounts through `lagrange-as`, not `setpriv`, `sudo -u` or `runuser -u`"
      ),
      rule("account_name_literal", &account_literal/1),
      only_in(
        "shell_tree_copy",
        @shell_globs,
        code_lines(&shell_tree_copy?/1),
        [@clone_script],
        @tree_copy
      ),
      forbids("elixir_tree_copy", @elixir_globs, ast(&elixir_tree_copy?/1), @tree_copy)
    ]
  end

  defp shell_tree_copy?(line) do
    @cp_command
    |> Regex.scan(line)
    |> Enum.any?(fn [command] ->
      Regex.match?(@recursive, command) and Regex.match?(@tree_name, command)
    end)
  end

  defp elixir_tree_copy?(
         {:|>, _, [source, {{:., _, [{:__aliases__, _, [:File]}, copy]}, _, args}]}
       )
       when copy in [:cp_r, :cp_r!],
       do: names_tree?([source | args])

  defp elixir_tree_copy?({{:., _, [{:__aliases__, _, [:File]}, copy]}, _, args})
       when copy in [:cp_r, :cp_r!],
       do: names_tree?(args)

  defp elixir_tree_copy?({{:., _, [{:__aliases__, _, [:System]}, :cmd]}, _, ["cp", args | _]}),
    do: Enum.any?(strings(args), &Regex.match?(@recursive, &1)) and names_tree?(args)

  defp elixir_tree_copy?(_node), do: false

  defp names_tree?(ast), do: Enum.any?(strings(ast), &Regex.match?(@tree_name, &1))

  defp strings(ast) do
    ast
    |> Macro.prewalker()
    |> Enum.filter(&is_binary/1)
  end

  defp configured(name, keys, matcher, message) do
    rule(name, fn root ->
      section = Gatehouse.Config.section(:shell, root)
      globs = Enum.flat_map(keys, &Keyword.get(section, &1, []))
      forbids(name, globs, matcher, message).check.(root)
    end)
  end

  defp account_literal(root) do
    section = Gatehouse.Config.section(:shell, root)

    case Keyword.get(section, :account_names, []) do
      [] ->
        []

      names ->
        name = "(?:" <> Enum.map_join(names, "|", &Regex.escape/1) <> ")"

        literal =
          Regex.compile!(
            "^\\s*(?:(?:export|readonly|local)\\s+)?[A-Za-z_]*(?:USER|ACCOUNT)=\\S*\\b#{name}\\b" <>
              "|^\\s*-?\\s*(?:become_user|user|owner|group)\\s*:\\s*[\"']?#{name}[\"']?\\s*$"
          )

        forbids(
          "account_name_literal",
          Keyword.get(section, :accounts, []),
          code_lines(&Regex.match?(literal, &1)),
          "an account name is read from `accounts.env` or the inventory's account map, not written out"
        ).check.(root)
    end
  end

  defp early_grep(source) do
    if Regex.match?(@pipefail, source),
      do: code_lines(&Regex.match?(@early_grep, &1)).(source),
      else: []
  end

  defp stat_bsd_first(source),
    do:
      code_lines(&(Regex.match?(@stat_format, &1) and not Regex.match?(@stat_probed, &1))).(
        source
      )

  defp code_lines(pred) do
    fn source ->
      for {line, n} <- source |> String.split("\n") |> Enum.with_index(1),
          not Regex.match?(~r/^\s*#/, line),
          pred.(line),
          do: n
    end
  end
end
