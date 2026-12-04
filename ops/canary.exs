# The products `mix lagrange.canary` builds at this checkout (testing/FR-295): a git source and its ref,
# or a directory of this checkout (testing/FR-1176). `elsewhere:` says where a product a host does not
# declare in LAGRANGE_CANARY_PRODUCTS is checked (testing/FR-1300).
%{
  axonn: [
    git: "git@github.com:GravitinoUp/axonn.io-elixir.git",
    ref: "main",
    elsewhere: "the operator's prepush canary and the product's own pin bump"
  ],
  example: [path: "examples/gatehouse_phoenix", blocking: true],
  reelsberry: [git: "https://github.com/GravitinoUp/reelsberry.git", ref: "main"]
}
