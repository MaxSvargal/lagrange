# AxonnSite

Reads a site someone else runs, under a destination policy the caller
supplies:

- `AxonnSite.Fetch`: one URL under the whole policy. It connects to the
  approved address, follows redirects itself through the policy, and
  refuses a body over its cap.
- `AxonnSite.Address`: where a fetch may go. The caller passes
  `destination: Module`, a module whose `resolve/2` answers
  `{:ok, destination}` or `{:error, refusal}`; with none, every address is
  refused.
- `AxonnSite.Robots`, `AxonnSite.Nav`, `AxonnSite.Links`,
  `AxonnSite.Discovery`: robots.txt, a page's navigation, the pages a brief
  links to, and a category search.
- `AxonnSite.Digest` and `AxonnSite.Html`: a page's readable text, and one
  attribute off a parsed element.

The library reads no application environment. `AxonnSite.Links` takes the
caller's `Task.Supervisor` as `:supervisor`.

## License

MIT. See `LICENSE`.
