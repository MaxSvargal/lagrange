# The `mix` a live-tier session finds first on its PATH. Each call is
# appended to $FAKE_MIX_LOG as one JSON line with its arguments and
# directory. $FAKE_MIX_RULES is a JSON list of `%{"match", "out", "exit",
# "sh"}`: the first rule whose `match` is a substring of the joined
# arguments answers, `sh` run by `sh -c` in the call's directory with the
# arguments in "$@", else `out` with status `exit`. Unmatched, `lagrange.loop`
# does not load and every other task prints "ok".
args = System.argv()
line = Enum.join(args, " ")
cwd = File.cwd!()

File.write!(
  System.fetch_env!("FAKE_MIX_LOG"),
  JSON.encode!(%{"args" => args, "cwd" => cwd}) <> "\n",
  [:append]
)

rules = JSON.decode!(File.read!(System.fetch_env!("FAKE_MIX_RULES")))

case Enum.find(rules, &String.contains?(line, &1["match"])) do
  %{"sh" => sh} ->
    {out, status} = System.cmd("sh", ["-c", sh, "mix" | args], stderr_to_stdout: true)
    IO.write(out)
    System.halt(status)

  %{} = rule ->
    IO.write(rule["out"] || "")
    System.halt(rule["exit"] || 0)

  nil ->
    case args do
      ["lagrange.loop" | _] ->
        IO.puts(~s|** (Mix) The task "lagrange.loop" could not be found|)
        System.halt(1)

      _ ->
        IO.puts("ok")
    end
end
