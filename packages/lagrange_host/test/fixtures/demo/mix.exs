defmodule Demo.MixProject do
  use Mix.Project

  def project do
    [
      app: :demo,
      version: "0.1.0",
      elixir: "~> 1.18",
      deps: [],
      releases: [demo: [steps: [:assemble, &write_commit/1]]]
    ]
  end

  def application, do: []

  defp write_commit(release) do
    File.write!(
      Path.join(release.path, "COMMIT"),
      System.fetch_env!("LAGRANGE_RELEASE_COMMIT") <> "\n"
    )

    release
  end
end
