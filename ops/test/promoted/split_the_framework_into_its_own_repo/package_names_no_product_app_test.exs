defmodule Axonn.Promoted.SplitTheFrameworkIntoItsOwnRepo.PackageNamesNoProductAppTest do
  @moduledoc "`platform/FR-057/S3` -- no package source or config names a product OTP app."
  use ExUnit.Case, async: true

  @moduletag closure: :tree

  @root Path.expand("../../../..", __DIR__)

  @tag scenario: "platform/FR-057/S3"
  test "no package lib or config names :axonn, :axonn_web or :axonn_admin" do
    naming =
      for file <- Path.wildcard(Path.join(@root, "packages/*/{lib,config}/**/*.{ex,exs}")),
          File.read!(file) =~ ~r/(?<![A-Za-z0-9_:]):axonn(_web|_admin)?(?![A-Za-z0-9_])/,
          do: Path.relative_to(file, @root)

    assert naming == []
  end
end
