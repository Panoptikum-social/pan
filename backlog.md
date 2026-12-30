# Backlog

Open work items and pending design decisions, kept here (rather than only in
Claude's per-machine memory) so they survive across computers. Last synced
2026-11-05.

---

## Open backlog items

### Miscellaneous open items

- **#768 API docs as OpenAPI 3, generated from code** (2026-12-19): the API
  documentation (`pages/api.md` in the qed site
  `/daten/DATA/rust/sites/blog.panoptikum.social`) is written by hand and
  drifts from the code; replace it with an OpenAPI 3 spec. Decided
  (#777–#781): `open_api_spex` next to the controller actions, API
  responses checked against the schema in tests, request validation with
  `CastAndValidate` not part of this (it changes the API's behaviour and
  needs its own decision). The pilot is built (2026-12-30): `POST /users` and
  the 6 public podcast GET routes, served at `/jsonapi/openapi.json`; code in
  `lib/pan_web/api/api_spec.ex` and `schemas.ex`. Still open:
  - The other 62 routes; actions without a description are marked
    `operation :name, false` in the two pilot controllers.
  - Choose the viewer (Swagger UI, Redoc or Scalar): self-hosted, no CDN
    (CSP, no third-party loads); api.md then links to it.

- **#786 Update the dependencies** (2026-12-30), after the security updates
  (#789, done):
  - **#790** What works without raising a version limit in mix.exs:
    bandit 1.16, finch 0.25, phoenix_ecto, mochiweb, ranch, websock,
    circular_buffer; hackney 4.15.1 with h2, quic and webtransport (then
    fetch some feeds on dev); mdex 0.16.1 with mdex_native 0.5.1 (mdex 0.16
    needs `mdex_native` as its own entry in mix.exs); mogrify 0.10 (breaking
    changes only in `create`/`canvas`, unused here); sobelow 0.20 (new
    engine, may report new findings), igniter, tidewave, lazy_html,
    tailwind, sourceror, rewrite, spitfire. npm: Alpine, CodeMirror,
    Tailwind, daisyUI, lib0 (then real clicks in the pad editor).
  - **#791** Bigger jumps, deferred; read the changelogs first: ecto/ecto_sql
    3.15, bcrypt_elixir 4.0, y_ex 0.16, gettext 1.1, eqrcode 0.3,
    test_server 1.0, topbar 3.0.

- **#787 `GET /jsonapi/categories` has no route** (2026-12-30): the
  `index` action (tree of categories) exists in the API's
  `CategoryController`, but the router only has `:show`. Removed from
  api.md; add the route or delete the action.

- **#788 Check findings that predate the #768 pilot** (2026-12-30):
  - `mix gettext.extract --check-up-to-date` fails: line references to
    `lib/pan_web/live/search.ex` in `frontend.pot` are outdated.
  - `mix sobelow` reports `File.write!` and `File.rm` in
    `lib/pan/feed_probe.ex:193` and `:195` (low confidence): review, then fix
    or mark as known.
  - `mix credo` reports `Pan.Parser.Download.follow_head` (nested too deep)
    and `PanWeb.Podcast.probe_url` (too complex).

- **#708 `mix credo --strict` findings.** 2 refactoring opportunities, 153
  code readability issues, 51 software design suggestions (2026-11-20);
  plain `mix credo` is clean on the files touched by #705. To be tackled
  separately.
