defmodule Ops.Gates.SourceRules.Shell do
  @moduledoc "Shell idioms shellcheck does not flag: an early-exit grep under `pipefail`, `stat -f` probed first, and bash 4 in operator scripts."

  @behaviour Gatehouse.SourceRules

  import Gatehouse.SourceRules

  @operator ["ops/*.sh", "ops/{ansible,caddy,ci,deploy,dev,host,scripts}/**/*.sh"]
  @scripts [".claude/hooks/*.sh", ".loop/*.sh", "docker/*.sh" | @operator]
  @pipefail ~r/^\s*set\s+-[a-z]*o\s+pipefail/m
  @early_grep ~r/\|\s*grep(?:\s+-[A-Za-z]+)*?\s+-[A-Za-z]*[qm]/
  @stat_format ~r/stat\s+-f\s+.?%/
  @stat_probed ~r/stat\s+-c\s+.?%.*stat\s+-f/
  @bash4 ~r/(?:declare\s+-[a-zA-Z]*A|local\s+-[a-zA-Z]*A|\bmapfile\b|\breadarray\b|\$\{[A-Za-z_][A-Za-z0-9_]*(?:\[[^\]]*\])?(?:,,?|\^\^?)\})/

  @impl true
  def rules do
    [
      forbids(
        "pipefail_early_grep",
        @scripts,
        &early_grep/1,
        "`| grep -q` or `-m` under pipefail fails on SIGPIPE when it matches; use `| grep PAT >/dev/null`"
      ),
      forbids(
        "stat_gnu_first",
        @scripts,
        &stat_bsd_first/1,
        "`stat -f '%...'` on GNU prints a filesystem report; probe `stat -c` first"
      ),
      forbids(
        "bash3_operator_scripts",
        @operator,
        code_lines(&Regex.match?(@bash4, &1)),
        "bash 4 only; macOS runs /bin/bash 3.2"
      )
    ]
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
