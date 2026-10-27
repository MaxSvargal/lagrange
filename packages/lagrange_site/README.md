# LagrangeSite

Reads a site someone else runs, under a destination policy the caller
supplies:

- `LagrangeSite.Fetch`: one URL under the whole policy. It connects to the
  approved address, follows redirects itself through the policy, and
  refuses a body over its cap.
- `LagrangeSite.Address`: where a fetch may go. The caller passes
  `destination: Module`, a module whose `resolve/2` answers
  `{:ok, destination}` or `{:error, refusal}`; with none, every address is
  refused.
- `LagrangeSite.Robots`, `LagrangeSite.Nav`, `LagrangeSite.Links`,
  `LagrangeSite.Discovery`: robots.txt, a page's navigation, the pages a brief
  links to, and a category search.
- `LagrangeSite.Digest` and `LagrangeSite.Html`: a page's readable text, and one
  attribute off a parsed element.

The library reads no application environment. `LagrangeSite.Links` takes the
caller's `Task.Supervisor` as `:supervisor`.

## License

MIT. See `LICENSE`.
