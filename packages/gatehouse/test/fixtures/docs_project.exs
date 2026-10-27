%{
  ".gatehouse.exs" => """
  [
    gates: [precommit: [:format, :doc_rules]],
    docs: [
      paths: ["AGENTS.md", "docs/*.md"],
      count: "docs/rules.count",
      bytes: "docs/bytes.ceiling",
      unenforced: "docs/unenforced.ceiling",
      known: ["lint.comments"],
      forbidden: [{"docs/how-to/*.md", "^ *ansible-playbook ", "run it through mix host.*"}]
    ]
  ]
  """,
  "AGENTS.md" => """
  # Agents

  Run the formatter. Code must be formatted. (check: format)
  """,
  "docs/testing.md" => """
  # Testing

  A test must name its scenario. (check: test/a_test.exs)

  Never sleep in a test. (unenforced)
  """,
  "docs/how-to/ok.md" => "Run `mix host.converge`.\n",
  "test/a_test.exs" => "",
  "docs/rules.count" => "# rules\n3\n",
  "docs/bytes.ceiling" => "# bytes\nAGENTS.md 200\ndocs/testing.md 200\n",
  "docs/unenforced.ceiling" => "# unenforced\n1\n"
}
