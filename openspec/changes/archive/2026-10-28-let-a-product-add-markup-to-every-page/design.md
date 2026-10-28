## Decisions

- A `{module, function}` pair, not a module with a fixed callback: a product
  can keep several page snippets in one component module and name the one
  the layout renders.
- The layout calls the component with its own assigns, so the component can
  read the request's page assigns.
- Rendered first in `<body>`, where analytics snippets ask to sit, ahead of
  the page so it loads before the page's own scripts run.
- The setting lives in the platform config beside `product_name:`, which the
  same layout already reads.
