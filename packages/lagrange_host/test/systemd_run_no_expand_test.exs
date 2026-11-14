# protects: deployment/FR-361, a `systemd-run` call in a shipped host script that carries a braced expansion passes
# `--expand-environment=no`, because systemd 254 and later expands `${...}` in the arguments of a transient unit and
# empties every braced expansion of an inline script (the prepush verdict and run files were never written)
defmodule LagrangeHost.SystemdRunNoExpandTest do
  use ExUnit.Case, async: true

  @scripts Path.wildcard(Path.join(LagrangeHost.priv(), "ansible/roles/*/files/*")) ++
             Path.wildcard(Path.join(LagrangeHost.priv(), "bin/*"))

  # Every statement that starts a line with `systemd-run`: its continuation lines and the lines of an open single quote.
  def statements(text) do
    {done, open} =
      text
      |> String.split("\n")
      |> Enum.reduce({[], nil}, fn line, {done, open} ->
        cond do
          open != nil ->
            close(done, open <> "\n" <> line)

          String.starts_with?(line, "systemd-run") ->
            close(done, line)

          true ->
            {done, nil}
        end
      end)

    if open, do: [open | done], else: done
  end

  defp close(done, text) do
    quotes = text |> String.graphemes() |> Enum.count(&(&1 == "'"))

    if rem(quotes, 2) == 0 and not String.ends_with?(text, "\\"),
      do: {[text | done], nil},
      else: {done, text}
  end

  def unguarded(text) do
    text
    |> statements()
    |> Enum.filter(&(&1 =~ "${" and not (&1 =~ "--expand-environment=no")))
  end

  test "the shipped scripts that call systemd-run are found" do
    calls = for file <- @scripts, s <- statements(File.read!(file)), do: {file, s}
    assert Enum.any?(calls, fn {f, _} -> String.ends_with?(f, "lagrange-prepush") end)
    assert Enum.any?(calls, fn {f, _} -> String.ends_with?(f, "lagrange-lane-gate") end)
  end

  test "no systemd-run call with a braced expansion lacks --expand-environment=no" do
    bad =
      for file <- @scripts,
          s <- unguarded(File.read!(file)),
          do: {Path.basename(file), String.slice(s, 0, 80)}

    assert bad == []
  end

  test "the guard check flags a call without the flag and passes one with it" do
    call = "systemd-run --user --unit=x \\\n  sh -c 'a=${1}' sh \"$b\"\n"
    assert [_] = unguarded(call)
    assert [] = unguarded(String.replace(call, "--user", "--user --expand-environment=no"))
  end
end
