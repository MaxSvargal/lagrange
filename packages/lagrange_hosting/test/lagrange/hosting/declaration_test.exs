defmodule Lagrange.Hosting.DeclarationTest do
  use ExUnit.Case, async: true
  use ExUnitProperties

  # guards: sandbox/FR-241 -- lagrange.yaml is read entry by entry, and a merge adds only what it lacks

  alias Lagrange.Hosting.Declaration

  @tag subject: "Lagrange.Hosting.Declaration/every-well-formed-entry-returned-every-malformed"
  property "every well-formed entry is returned and every malformed one is reported by line" do
    check all(entries <- list_of(host_entry(), max_length: 8), max_runs: 200) do
      {lines, _next} =
        Enum.map_reduce(entries, 2, fn {_kind, text, _host} = entry, line ->
          {{entry, line}, line + length(String.split(text, "\n", trim: true))}
        end)

      yaml = "hosts:\n" <> Enum.map_join(entries, "", fn {_kind, text, _host} -> text end)
      {parsed, findings} = Declaration.parse(yaml)

      expected_hosts =
        for {{:ok, _text, host}, line} <- lines, do: %{host: host, port: 443, line: line}

      expected_lines = for {{:bad, _text, _host}, line} <- lines, do: line

      assert parsed.hosts == expected_hosts
      assert Enum.map(findings, & &1.line) == expected_lines
    end
  end

  describe "reconcile_workspace/3" do
    @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
    @tag scenario: "deployment/FR-121/S7"
    test "reads the file under its old name, and the new name first", %{tmp_dir: workspace} do
      project = %{id: "project"}
      File.write!(Path.join(workspace, "axonn.yaml"), "- not a map\n")

      assert {:ok, %{findings: [%{line: 1}]}} =
               Declaration.reconcile_workspace(project, workspace)

      File.write!(Path.join(workspace, "lagrange.yaml"), "\n\n- not a map\n")

      assert {:ok, %{findings: [%{line: 3}]}} =
               Declaration.reconcile_workspace(project, workspace)
    end

    @tag tmp_dir: Gatehouse.Tests.TmpDir.run()
    @tag scenario: "deployment/FR-121/S7"
    test "an entry only the old file declares survives the new file", %{tmp_dir: workspace} do
      File.write!(
        Path.join(workspace, "axonn.yaml"),
        Declaration.render(%{next_steps: [%{id: "from_old", say: "Old."}]})
      )

      File.write!(
        Path.join(workspace, "lagrange.yaml"),
        Declaration.render(%{next_steps: [%{id: "from_new", say: "New."}]})
      )

      assert {:ok, %{next_steps: steps}} =
               Declaration.reconcile_workspace(%{id: "project"}, workspace)

      assert steps |> Enum.map(& &1.id) |> Enum.sort() == ["from_new", "from_old"]
    end
  end

  defp host_entry do
    gen all(
          host <- map(string(?a..?z, min_length: 1, max_length: 6), &"#{&1}.example.com"),
          kind <- member_of([:ok, :no_port, :bad_port, :no_host, :scalar])
        ) do
      host = "#{System.unique_integer([:positive])}#{host}"

      case kind do
        :ok -> {:ok, "  - host: #{host}\n    port: 443\n", host}
        :no_port -> {:bad, "  - host: #{host}\n", host}
        :bad_port -> {:bad, "  - host: #{host}\n    port: 70000\n", host}
        :no_host -> {:bad, "  - port: 443\n", host}
        :scalar -> {:bad, "  - #{host}\n", host}
      end
    end
  end

  @tag subject: "Lagrange.Hosting.Declaration/file-does-parse-finding-line"
  test "a file that does not parse is one finding with its line" do
    assert {%{hosts: []}, [%{line: 1, message: "the file does not parse" <> _}]} =
             Declaration.parse("hosts: [unclosed\n")
  end

  @tag subject: "Lagrange.Hosting.Declaration/name-declared-twice-reported-second-line"
  test "a name declared twice is reported at its second line" do
    yaml = "settings:\n  - name: CURRENCY\n  - name: CURRENCY\n"

    assert {%{settings: [%{name: "CURRENCY", line: 2}]}, [%{line: 3, message: message}]} =
             Declaration.parse(yaml)

    assert message =~ "declared twice"
  end

  @tag subject: "Lagrange.Hosting.Declaration/what-render-writes-parse-reads-back"
  test "what render writes, parse reads back" do
    entries = %{
      secrets: [%{name: "STRIPE_SECRET_KEY", needed_for: ~s(Taking "payment": now)}],
      hosts: [%{host: "api.stripe.com", port: 443}]
    }

    assert {%{
              secrets: [%{name: "STRIPE_SECRET_KEY", needed_for: ~s(Taking "payment": now)}],
              hosts: [%{host: "api.stripe.com", port: 443}]
            }, []} = Declaration.parse(Declaration.render(entries))
  end

  @tag subject: "Lagrange.Hosting.Declaration/merge-adds-only-entries-file-lacks-twice"
  test "a merge adds only the entries the file lacks, and twice is once" do
    mine = "secrets:\n  - name: ADMIN_PASSWORD\n    works_without: true\n"

    item =
      "secrets:\n  - name: ADMIN_PASSWORD\n  - name: SMTP_KEY\nhosts:\n  - host: smtp.example.com\n    port: 587\n"

    merged = Declaration.merge(mine, item)

    assert {%{
              secrets: [%{name: "ADMIN_PASSWORD", works_without: true}, %{name: "SMTP_KEY"}],
              hosts: [%{host: "smtp.example.com", port: 587}]
            }, []} = Declaration.parse(merged)

    assert Declaration.merge(merged, item) == merged
  end

  @tag subject: "Lagrange.Hosting.Declaration/secret-s-pattern-webhook-read-render-writes"
  test "a secret's pattern and a webhook are read, and render writes them back" do
    yaml = ~S"""
    secrets:
      - name: YOOKASSA_SECRET_KEY
        pattern: '\b(live|test)_[A-Za-z0-9_-]{20,}\b'
    webhooks:
      - path: /webhooks/yookassa
        secret: YOOKASSA_WEBHOOK_SECRET
    """

    assert {%{secrets: [secret], webhooks: [webhook]} = entries, []} = Declaration.parse(yaml)
    assert secret.pattern == ~S"\b(live|test)_[A-Za-z0-9_-]{20,}\b"
    assert %{path: "/webhooks/yookassa", secret: "YOOKASSA_WEBHOOK_SECRET"} = webhook

    assert {%{
              secrets: [%{pattern: ~S"\b(live|test)_[A-Za-z0-9_-]{20,}\b"}],
              webhooks: [%{path: "/webhooks/yookassa", secret: "YOOKASSA_WEBHOOK_SECRET"}]
            }, []} = Declaration.parse(Declaration.render(entries))
  end

  @tag subject: "Lagrange.Hosting.Declaration/pattern-does-compile-webhook-path-findings-line"
  test "a pattern that does not compile and a webhook with no path are findings by line" do
    yaml = """
    secrets:
      - name: BROKEN_KEY
        pattern: "(unclosed"
      - name: FINE_KEY
    webhooks:
      - secret: FINE_KEY
      - path: webhooks/relative
    """

    {entries, findings} = Declaration.parse(yaml)
    assert Enum.map(entries.secrets, & &1.name) == ["FINE_KEY"]
    assert entries.webhooks == []
    assert Enum.map(findings, & &1.line) == [2, 6, 7]
  end

  @tag subject: "Lagrange.Hosting.Declaration/drop-removes-what-item-declared-keeps-what"
  test "a drop removes what the item declared and keeps what another item still needs" do
    mine =
      "secrets:\n  - name: ADMIN_PASSWORD\n  - name: SMTP_KEY\n" <>
        "hosts:\n  - host: smtp.example.com\n    port: 587\n  - host: api.example.com\n    port: 443\n"

    item =
      "secrets:\n  - name: SMTP_KEY\nhosts:\n  - host: smtp.example.com\n    port: 587\n  - host: api.example.com\n    port: 443\n"

    other = "hosts:\n  - host: api.example.com\n    port: 443\n"

    assert {%{
              secrets: [%{name: "ADMIN_PASSWORD"}],
              hosts: [%{host: "api.example.com", port: 443}]
            }, []} = Declaration.parse(Declaration.drop(mine, item, [other]))

    assert Declaration.drop(mine, "hosts:\n  - host: other.example.com\n    port: 443\n") == mine
    malformed = "hosts:\n  - host: api.example.com\n"
    assert Declaration.drop(malformed, item) == malformed
  end

  @tag subject: "Lagrange.Hosting.Declaration/file-malformed-entry-rewritten-merge"
  test "a file with a malformed entry is not rewritten by a merge" do
    mine = "hosts:\n  - host: api.example.com\n"
    assert Declaration.merge(mine, "secrets:\n  - name: SMTP_KEY\n") == mine
  end

  @tag subject: "Lagrange.Hosting.Declaration/every-section-read-fields"
  test "every section is read with its fields" do
    yaml = """
    secrets:
      - name: STRIPE_SECRET_KEY
        needed_for: Taking payment at checkout.
        works_without: true
        default: STRIPE_SECRET_KEY
    settings:
      - name: CURRENCY
        default: usd
    next_steps:
      - id: owner_password
        say: Change the owner password.
    """

    assert {%{
              secrets: [
                %{name: "STRIPE_SECRET_KEY", works_without: true, default: "STRIPE_SECRET_KEY"}
              ],
              settings: [%{name: "CURRENCY", default: "usd", line: 7}],
              next_steps: [%{id: "owner_password", say: "Change the owner password."}]
            }, []} = Declaration.parse(yaml)
  end
end
