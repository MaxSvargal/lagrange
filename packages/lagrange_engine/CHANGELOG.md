# Changelog

## 0.1.0

### Breaking

- The pipeline DSL's `lifecycle survivors` option is gone, with
  `Lagrange.Engine.Pipelines.survivors/0`: no pipeline set it, and a
  suspension releases every waiting job of the run.
