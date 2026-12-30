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
  from the qed site into the app: own pages under `/docs/api` without external
  viewer (#795), built with #796 and #800, not linked yet. Until #798, api.md stays
  the valid documentation. Still open:
  - **#797 Describe the remaining routes**, with schema tests. Done: packages
    a to c. Open: d) likes, follows, subscriptions, OPML, feed backlog, own
    podcasts (`operation :name, false` in the podcast controller). Bugs found
    on the way get their own number.
  - **#798 Move, when all routes are described**: footer link and the "API"
    entry in the qed menu lead to `/docs/api`, api.md becomes a short pointer
    (manuals and blog posts link to it), the "being built up" notes in the
    page's introduction and in `ApiSpec` go, a test makes sure that every API
    route is described.

- **API bugs found while describing the routes (#797c)**, 2026-12-30:
  - **#809** The pagination links of `GET /jsonapi/recommendations` lead to
    the episodes (`api_episode_url`).
  - **#810** `user-name` of a recommendation is always null, except in the
    recommendations included in podcasts, episodes and chapters.
  - **#811** `GET /jsonapi/recommendations/random` never includes the
    category (`Recommendation` has no such field, `struct/2` drops it), ends
    in a 500 for podcasts without a category (25 on dev) and can pick blocked
    podcasts.
  - **#812** `PATCH /jsonapi/pan/update_user` saves the changes, but answers
    with the old values.
  - **#813** Creating a recommendation ends in a 500 for an unknown episode or
    chapter, an empty comment and IDs sent as JSON numbers. The docs offer
    form data only; once fixed, add JSON.

- **#791 Bigger dependency jumps** (2026-12-30), deferred; read the
  changelogs first: ecto/ecto_sql 3.15, bcrypt_elixir 4.0, y_ex 0.16,
  gettext 1.1, eqrcode 0.3, test_server 1.0, topbar 3.0.

- **#708 `mix credo --strict` findings.** 2 refactoring opportunities, 153
  code readability issues, 51 software design suggestions (2026-11-20);
  plain `mix credo` is clean on the files touched by #705. To be tackled
  separately.
