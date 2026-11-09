# The products `mix lagrange.canary` builds at this checkout (testing/FR-295): a git source and its ref,
# or a directory of this checkout (testing/FR-1176).
%{
  axonn: [git: "git@github.com:GravitinoUp/axonn.io-elixir.git", ref: "main"],
  example: [path: "examples/gatehouse_phoenix", blocking: true],
  reelsberry: [git: "https://github.com/GravitinoUp/reelsberry.git", ref: "main"]
}
