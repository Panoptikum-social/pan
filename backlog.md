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
  needs its own decision). The pilot is built (2026-12-30): `POST /users`,
  the 6 public podcast GET routes and `GET /categories`, served at `/jsonapi/openapi.json`; code in
  `lib/pan_web/api/api_spec.ex` and `schemas.ex`. The documentation moves
  from the qed site into the app: own page `/docs/api` without external
  viewer (#795), built with #796, not linked yet. Until #798, api.md stays
  the valid documentation. Still open:
  - **#797 Describe the other 62 routes**, with schema tests, in four
    packages: a) episodes, chapters, enclosures, feeds, alternate feeds;
    b) personas, gigs, engagements, delegations; c) categories, languages,
    recommendations, search, users, login; d) likes, follows, subscriptions,
    OPML, feed backlog, own podcasts. Actions without a description are
    marked `operation :name, false` in the user, podcast and category
    controllers. Bugs found on the way get their own number.
  - **#798 Move, when all routes are described**: footer link and the "API"
    entry in the qed menu lead to `/docs/api`, api.md becomes a short pointer
    (manuals and blog posts link to it), the "being built up" notes in the
    page's introduction and in `ApiSpec` go, a test makes sure that every API
    route is described.

- **#799 `created-at` is always null in the login response** (2026-12-30):
  `Api.SessionController` puts the time into `inserted_at`, `SessionView`
  reads `created_at`. Found while checking the texts for #796.

- **#791 Bigger dependency jumps** (2026-12-30), deferred; read the
  changelogs first: ecto/ecto_sql 3.15, bcrypt_elixir 4.0, y_ex 0.16,
  gettext 1.1, eqrcode 0.3, test_server 1.0, topbar 3.0.

- **#708 `mix credo --strict` findings.** 2 refactoring opportunities, 153
  code readability issues, 51 software design suggestions (2026-11-20);
  plain `mix credo` is clean on the files touched by #705. To be tackled
  separately.
