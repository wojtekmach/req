# Contributing to Req

## Getting started

Req requires Elixir 1.18 or later (see `mix.exs`).

```shell
git clone https://github.com/wojtekmach/req
cd req
mix deps.get
mix test.adapters
```

When developing on macOS, you may need extra linker flags to compile Brotli,
see the "Development" section of the [README](README.md).

## Running tests

Req supports multiple HTTP adapters and the suite runs against each of them.

  * `mix test.adapters` runs `mix test` once per adapter (finch, httpc, mint,
    and plug by default). Set `REQ_ADAPTERS=finch,mint` to pick a subset.
  * `mix test` runs against a single adapter, Finch by default. Use
    `REQ_ADAPTER=httpc mix test` to choose another one.
  * `mix test.all` also runs the tests tagged `:integration`, which talk to
    external services.

Tests use `Req.Case` from `test/test_helper.exs`, which starts a local server
(or uses the `:plug` adapter) so most tests need no network.

## Before you open a pull request

CI runs these checks:

```shell
mix format --check-formatted
mix deps.unlock --check-unused
mix compile --no-optional-deps --warnings-as-errors
REQ_ADAPTERS=finch,mint,plug mix test.adapters --slowest 5 --warnings-as-errors
```

The tests run on Elixir 1.18 and 1.20. The `--warnings-as-errors` run and the
format check use Elixir 1.20, so an older local version may format differently.
The `httpc` adapter is not run in CI, and a separate `--only integration` job
runs with `continue-on-error`. Optional dependencies (`plug`, `nimble_csv`,
`brotli`) must not be required to compile Req.

## What maintainers look for

### Discuss first, keep the scope small

  * Open an issue or ask in the PR before starting a large feature, and be
    ready to explain the use case and whether other HTTP clients (curl,
    Requests, Tesla, Plug) do the same.
  * When there is precedent, follow it: curl for redirects, `--json`, and
    `--remote-name`; Plug for header handling.
  * Do not add features "for later". If nobody needs it yet, leave it out.
  * For a large feature, propose the whole API before the code.

### Core vs. plugin

Req is meant to be extended through custom steps packaged as plugins; see
"Related Packages" in the README (to get yours listed, send a PR).
Integrations for a particular service and extras that a user can do with a few
lines of step code are better as a separate package. Req itself does ship
generic building blocks, such as `:aws_sigv4` signing. Computed properties on
the response and other duplicates of the existing API have been declined.
Be cautious about new dependencies; if one is needed it should be optional.

### Code

  * Raise with a clear message on invalid input rather than silently ignoring it.
  * Prefer options over `request.private` for configuration, and keep `private`
    small.
  * Mark new public functions `@doc false` when their API is not settled yet.
  * Avoid one-line wrapper functions, and avoid multi-clause `with` where
    `if`/`case` is clearer.

### Tests

  * Add a test for every behavior change or bug fix, one that fails without
    the change.
  * Keep tests simple and deterministic, and use the local `:plug` or a custom
    adapter rather than the network where possible.

### Documentation

  * Document every new option in the `Req.new/1` options list and in the docs
    of the step or module that handles it.
  * Keep doc examples short and runnable as doctests.
