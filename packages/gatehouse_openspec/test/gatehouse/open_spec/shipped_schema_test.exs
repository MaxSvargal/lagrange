defmodule Gatehouse.OpenSpec.ShippedSchemaTest do
  use ExUnit.Case, async: true

  import Gatehouse.OpenSpec.TreeFixture

  @moduletag tmp_dir: Gatehouse.Tests.TmpDir.run()

  unless System.find_executable("openspec"),
    do: @moduletag(skip: "the openspec CLI is not on PATH")

  @priv Path.expand("../../../priv", __DIR__)

  test "a repository holding only config.yaml validates a change against the shipped schema",
       %{tmp_dir: tmp} do
    repo = Path.join(tmp, "repo")
    put(repo, "openspec/config.yaml", "schema: lagrange\n")

    assert {_, 0} = openspec(repo, @priv, ~w(new change add-a-thing))

    assert {status, 0} = openspec(repo, @priv, ~w(status --change add-a-thing --json))
    status = status |> json_part() |> JSON.decode!()
    assert status["schemaName"] == "lagrange"

    assert Enum.map(status["artifacts"], & &1["id"]) ==
             ~w(proposal contract specs design tasks)

    put(repo, "openspec/changes/add-a-thing/proposal.md", """
    ## Why

    A repository needs a thing it can keep across restarts.

    ## What Changes

    - Keeps the thing.
    """)

    put(repo, "openspec/changes/add-a-thing/specs/things/spec.md", """
    ## ADDED Requirements

    ### Requirement: The thing is kept

    The system SHALL keep the thing across a restart.

    #### Scenario: Kept

    - **WHEN** the system restarts
    - **THEN** the thing is still there
    """)

    assert {output, 0} = openspec(repo, @priv, ~w(validate add-a-thing --type change))
    assert output =~ "is valid"

    assert {done, 0} = openspec(repo, @priv, ~w(status --change add-a-thing --json))

    assert %{"proposal" => "done", "contract" => "ready"} =
             done |> json_part() |> JSON.decode!() |> Map.fetch!("artifacts") |> by_id()
  end

  test "the validity check honours a change's skip_specs under the shipped minimal schema",
       %{tmp_dir: tmp} do
    repo = Path.join(tmp, "repo")
    put(repo, "openspec/config.yaml", "schema: lagrange\n")
    put(repo, "openspec/specs/.keep", "")

    put(
      repo,
      "openspec/changes/tidy-a-thing/.openspec.yaml",
      "schema: lagrange-minimal\nskip_specs: true\n"
    )

    put(repo, "openspec/changes/tidy-a-thing/proposal.md", """
    ## Why

    A repository needs its tooling tidied before it grows.

    ## What Changes

    - Tidies the tooling.
    """)

    assert Gatehouse.OpenSpec.Validity.failed_items(
             repo,
             ~w(openspec validate --all --no-interactive)
           ) ==
             {:ok, []}

    assert {_, status} = openspec(repo, tmp, ~w(validate tidy-a-thing --type change))
    assert status != 0
  end

  @tag scenario: "deployment/FR-121/S8"
  test "a repository still naming the old schema resolves through its alias", %{tmp_dir: tmp} do
    repo = Path.join(tmp, "repo")
    put(repo, "openspec/config.yaml", "schema: axonn\n")

    assert {_, 0} = openspec(repo, @priv, ~w(new change add-a-thing))
    assert {status, 0} = openspec(repo, @priv, ~w(status --change add-a-thing --json))

    assert Enum.map(JSON.decode!(json_part(status))["artifacts"], & &1["id"]) ==
             ~w(proposal contract specs design tasks)
  end

  test "without the shipped defaults the same repository has no such schema", %{tmp_dir: tmp} do
    repo = Path.join(tmp, "repo")
    put(repo, "openspec/config.yaml", "schema: lagrange\n")
    change(repo, "add-a-thing")
    put(repo, "openspec/changes/add-a-thing/.openspec.yaml", "schema: lagrange\n")

    empty = Path.join(tmp, "empty")
    File.mkdir_p!(empty)

    assert {output, status} = openspec(repo, empty, ~w(status --change add-a-thing))
    assert status != 0
    assert output =~ "Unknown schema 'lagrange'"
  end

  defp openspec(repo, data_home, args) do
    System.cmd("openspec", args ++ ["--no-color"],
      cd: repo,
      env: [{"XDG_DATA_HOME", data_home}, {"OPENSPEC_TELEMETRY", "0"}],
      stderr_to_stdout: true
    )
  end

  defp json_part(output),
    do: output |> String.split("\n") |> Enum.drop_while(&(&1 != "{")) |> Enum.join("\n")

  defp by_id(artifacts), do: Map.new(artifacts, &{&1["id"], &1["status"]})
end
