defmodule Lagrange.Loop.BoundedTest do
  # protects: coding-loop/FR-12244 what a loop command puts into a client's
  # context stays within one bound and names what it left out.
  use Lagrange.Loop.Case, async: false
  use ExUnitProperties

  import ExUnit.CaptureIO

  alias Lagrange.Loop.{Bounded, Mcp}
  alias Lagrange.Loop.Store.{Hold, Item}

  @bytes 16_384

  setup do
    LagrangeTestKit.Env.with_env(%{"LAGRANGE_PERSON" => "ann", "LAGRANGE_SESSION_ID" => nil})
    :ok
  end

  defp fixture(dir) do
    root = repo!(dir, %{"c" => %{tasks: tasks(["1.1 One"])}})
    File.cd!(root, fn -> File.cwd!() end)
  end

  defp loop!(root, args),
    do: File.cd!(root, fn -> capture_io(fn -> Mix.Tasks.Lagrange.Loop.run(args) end) end)

  defp tool(root, name, args, opts \\ []) do
    line =
      JSON.encode!(%{
        jsonrpc: "2.0",
        id: 1,
        method: "tools/call",
        params: %{name: name, arguments: %{args: args}}
      })

    %{"result" => %{"content" => [%{"text" => text}]} = result} =
      File.cd!(root, fn -> Mcp.handle(line, [root: root] ++ opts) end)

    {text, result}
  end

  defp seed!(root) do
    for n <- 1..65 do
      Ash.create!(
        Hold,
        %{
          repo_root: root,
          target: "change:deferred-change-#{n}",
          by: "file",
          reason: "deferred to v3: not needed for the release #{String.duplicate("r", 300)}"
        },
        action: :place
      )
    end

    for n <- 1..500 do
      Ash.create!(
        Item,
        %{
          repo_root: root,
          kind: "question",
          addressee: "person",
          reason: "question #{n} #{String.duplicate("q", 380)}"
        },
        action: :open
      )
    end
  end

  @tag scenario: "coding-loop/FR-12244/S1"
  test "status over the bound keeps every section's title and count", %{dir: dir} do
    root = fixture(dir)
    seed!(root)

    whole = byte_size(Lagrange.Loop.Status.report(root))
    out = loop!(root, ["status"])

    assert whole > @bytes
    assert byte_size(out) <= @bytes + 1
    assert out =~ ~r/\Acut to 16384 of \d+ bytes/
    assert out =~ ~r/^Holds: \[65 lines\]$/m
    assert out =~ ~r/^\+\d+ more: mix lagrange\.loop status --section Holds$/m

    section = loop!(root, ["status", "--section", "holds"])
    for n <- 1..65, do: assert(section =~ "deferred-change-#{n}")
    refute section =~ "cut to"

    assert_raise Mix.Error, ~r/no section "nothing".*Holds/s, fn ->
      loop!(root, ["status", "--section", "nothing"])
    end

    json = JSON.decode!(loop!(root, ["status", "--json"]))
    assert is_map(json) and not is_map_key(json, "bounded")
  end

  @tag scenario: "coding-loop/FR-12244/S2"
  test "every tool's answer is bounded, and the shell's is whole", %{dir: dir} do
    root = fixture(dir)
    seed!(root)

    shell = loop!(root, ["inbox"])
    assert byte_size(shell) > 200_000

    {text, _} = tool(root, "inbox", [])
    assert byte_size(text) <= @bytes

    assert text =~
             ~r/\Acut to 16384 of \d+ bytes; the whole, in a shell: mix lagrange\.loop inbox\n/

    assert text =~ ~r/^\+\d+ more$/m

    whole = %{"runs" => Enum.to_list(1..20_000), "red_main" => nil}

    {json, _} =
      tool(root, "status", ["--json"],
        env: %{"LAGRANGE_HOSTS" => "box=loop@box:/srv/p"},
        host_cmd: fn "ssh", _args -> {JSON.encode!(whole) <> "\n", 0} end
      )

    assert byte_size(json) <= @bytes

    assert %{"red_main" => nil, "bounded" => %{"cut" => 1, "members" => cut, "whole" => command}} =
             JSON.decode!(json)

    assert %{"runs" => %{"count" => 20_000}} = cut
    assert command =~ "mix lagrange.loop 'status' '--json'"
  end

  @tag scenario: "coding-loop/FR-12244/S3"
  test "an answer over SSH is bounded too and keeps the exit status", %{dir: dir} do
    out = Enum.map_join(1..5000, "\n", &"line #{&1} of a log") <> "\n"

    {text, _} =
      tool(fixture(dir), "log", ["ab12"],
        env: %{"LAGRANGE_HOSTS" => "box=loop@box:/srv/p"},
        host_cmd: fn "ssh", _args -> {out, 3} end
      )

    assert byte_size(text) <= @bytes

    assert text =~
             "the whole, in a shell: ssh loop@box \"cd '/srv/p' && mix lagrange.loop 'log' 'ab12'\"\n"

    assert text =~ "line 1 of a log\n"
    assert String.ends_with?(text, "exit status 3\n")
    assert Bounded.text("short\n", "x") == "short\n"
  end

  @tag scenario: "coding-loop/FR-12244/S4"
  property "any text and any JSON stays within the bound" do
    check all(
            words <- list_of(string(:printable, max_length: 40), max_length: 60),
            times <- integer(1..40),
            names <- list_of(string(:alphanumeric, min_length: 1), max_length: 60),
            copies <- integer(1..30),
            max_runs: 60
          ) do
      lines = Enum.map(words, &String.duplicate(&1, times))
      titles = for n <- 1..copies, name <- names, do: "#{name}#{n}"
      text = Enum.join(lines ++ Enum.map(titles, &"#{&1}:\n  row\n"), "\n")
      out = Bounded.text(text, "whole")
      assert byte_size(out) <= @bytes and String.valid?(out)
      if byte_size(text) <= @bytes, do: assert(out == text)

      json =
        JSON.encode!(Map.new(Enum.with_index(titles ++ lines), fn {v, i} -> {"#{i}#{v}", v} end))

      out = Bounded.text(json, "whole")
      assert byte_size(out) <= @bytes
      assert is_map(JSON.decode!(out))
    end
  end
end
