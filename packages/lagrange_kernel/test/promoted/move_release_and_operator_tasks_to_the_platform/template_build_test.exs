defmodule Lagrange.Platform.Promoted.MoveReleaseAndOperatorTasksToThePlatform.TemplateBuildTest do
  @moduledoc """
  Promoted out of the archived change move-release-and-operator-tasks-to-the-platform.

  `testing/FR-078/S1` -- a second product's suite builds its template without
  the builder: the platform's template files and build read nothing of
  `apps/acme`.
  """
  use ExUnit.Case, async: true

  alias Lagrange.Platform.Release.Template

  @builder Path.expand("../../../../../apps/acme", __DIR__)

  @tag scenario: "testing/FR-078/S1"
  test "the template's files and build hold nothing of the builder's" do
    {dir, _args, _env} = Template.build([], Mix.Project.deps_path())

    assert [] ==
             Enum.filter(
               [dir | Lagrange.Platform.Release.template_files()],
               &String.starts_with?(&1, @builder <> "/")
             )

    assert Enum.all?(Lagrange.Platform.Release.template_files(), &File.exists?/1)
  end
end
