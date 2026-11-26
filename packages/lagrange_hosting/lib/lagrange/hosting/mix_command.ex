defmodule Lagrange.Hosting.MixCommand do
  @moduledoc """
  A sandbox mix task that skips mix's dependency check while the
  dependencies are unchanged since a full check passed (`agents/FR-354`),
  running it once more with the check when the skipped form fails the way a
  build racing another mix fails (`agents/FR-548`), and a `mix deps.get` that keeps the compiled dependencies it did not change
  (`agents/FR-490`).
  """
  @moduledoc tier: :public

  @skip "do deps.loadpaths --no-deps-check + "
  @untouched ["deps.", "hex."]
  @raced "is not loaded and could not be found|Waiting for lock on the build directory"
  @rebuilt "lagrange: a dependency build was cut short; rebuilding it with the dependency check"

  @doc """
  The shell command that runs `command`, a `mix <task>` line, from the
  application's root. Options:

    * `:env` -- the mix environment the task runs in, `MIX_ENV` or `dev` by
      default.
    * `:launcher` -- what runs mix, `"mix"` by default.

  `mix deps.get` keeps every dependency's build when the lock, the vendored
  sources and the fetched dependencies come out of it unchanged
  (`sandbox/FR-303`) and resolves offline first, fetching online
  only when that fails (`sandbox/FR-290`): mix otherwise rebuilds from scratch every
  package that depends on a path dependency, on every run. Any other command,
  and any other `deps.*` or `hex.*` task, is returned unchanged.
  """
  @spec command(String.t(), keyword()) :: String.t()
  def command(command, opts \\ [])

  def command("mix deps.get" <> _ = command, _opts) do
    "{ k=$(mktemp -d 2>/dev/null); b=$(#{inputs()}); " <>
      "if [ -n \"$k\" ]; then for f in _build/*/lib/*/.mix/compile.elixir_scm; do " <>
      "[ -f \"$f\" ] && mkdir -p \"$k/${f%/*}\" && cp -p \"$f\" \"$k/$f\"; done; fi; " <>
      "{ HEX_OFFLINE=1 #{command} || #{command}; }; s=$?; " <>
      "if [ -n \"$k\" ] && [ $s -eq 0 ] && [ \"$(#{inputs()})\" = \"$b\" ]; then " <>
      "(cd \"$k\" && find . -type f) | while IFS= read -r f; do " <>
      "[ -f \"$f\" ] || { [ -d \"${f%/*}\" ] && cp -p \"$k/$f\" \"$f\"; }; done; fi; " <>
      "[ -n \"$k\" ] && rm -rf \"$k\"; (exit $s); }"
  end

  def command("mix " <> task = command, opts) do
    if String.starts_with?(task, @untouched) do
      command
    else
      launcher = Keyword.get(opts, :launcher, "mix")
      env = Keyword.get(opts, :env, "${MIX_ENV:-dev}")
      marker = "_build/.lagrange-deps-#{env}"

      checked =
        "#{launcher} #{task}; s=$?; " <>
          "if [ $s -eq 0 ]; then { mkdir -p _build && echo \"$fp\" > #{marker}; } 2>/dev/null; fi"

      "{ fp=$(#{fingerprint()}); " <>
        "if [ \"$(cat #{marker} 2>/dev/null)\" = \"$fp\" ]; then " <>
        "o=_build/.lagrange-out.$$; e=_build/.lagrange-err.$$; " <>
        "#{launcher} #{@skip}#{task} >\"$o\" 2>\"$e\"; s=$?; " <>
        "if [ $s -ne 0 ] && { grep -Eq '#{@raced}' \"$o\" \"$e\" || " <>
        "{ grep -q 'Compilation error in file' \"$o\" \"$e\" && " <>
        "grep -q 'UndefinedFunctionError' \"$o\" \"$e\"; }; }; then " <>
        "rm -f \"$o\" \"$e\" #{marker}; #{cut_short(env)} || :; " <>
        "echo 'lagrange: the build raced another mix; running it again with the dependency check' >&2; " <>
        "#{checked}; " <>
        "elif [ $s -ne 0 ] && #{cut_short(env)}; then rm -f \"$o\" \"$e\" #{marker}; " <>
        "echo '#{@rebuilt}' >&2; #{checked}; " <>
        "else cat \"$o\"; cat \"$e\" >&2; rm -f \"$o\" \"$e\"; fi; " <>
        "(exit $s); " <>
        "else #{checked}; " <>
        "if [ $s -ne 0 ] && #{cut_short(env)}; then echo '#{@rebuilt}' >&2; #{checked}; fi; " <>
        "(exit $s); fi; }"
    end
  end

  def command(command, _opts), do: command

  # True when it removed a build whose `.app` lists a module with no `.beam`,
  # which an interrupted compile or copy leaves and mix's check never notices.
  defp cut_short(env) do
    "{ h=1; for a in _build/#{env}/lib/*/ebin/*.app; do [ -f \"$a\" ] || continue; " <>
      "d=${a%/ebin/*}; for m in $(tr -d '\\n ' <\"$a\" | " <>
      "sed -n 's/.*{modules,\\[\\([^]]*\\)\\]}.*/\\1/p' | tr ',' ' ' | tr -d \"'\"); do " <>
      "[ -f \"$d/ebin/$m.beam\" ] || { rm -rf \"$d\"; h=0; break; }; done; done; [ $h -eq 0 ]; }"
  end

  # A dependency's `.hex` or checked-out git `HEAD` moves when mix fetches it
  # under an unchanged lock, and mix then rebuilds its parents too.
  defp inputs do
    "{ cat mix.lock; find vendor -type f | LC_ALL=C sort | " <>
      "while IFS= read -r f; do echo \"$f\"; cat \"$f\"; done; " <>
      "for d in deps/*/; do echo \"$d\"; cat \"$d.hex\" \"$d.git/HEAD\"; done; } 2>/dev/null | cksum"
  end

  defp fingerprint do
    "{ cat mix.exs mix.lock; find vendor -type f | LC_ALL=C sort | " <>
      "while IFS= read -r f; do echo \"$f\"; cat \"$f\"; done; ls deps; } 2>/dev/null | cksum"
  end
end
