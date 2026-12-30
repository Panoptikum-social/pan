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
  - **#797 Describe the remaining routes**, with schema tests, in packages.
    Done: a) episodes, chapters, enclosures, feeds; b) personas, gigs,
    engagements, delegations. Open: c) categories, languages,
    recommendations, search, users, login; d) likes, follows, subscriptions,
    OPML, feed backlog, own podcasts. Actions without a description are
    marked `operation :name, false` in the user, podcast and category
    controllers. Bugs found on the way get their own number.
  - **#798 Move, when all routes are described**: footer link and the "API"
    entry in the qed menu lead to `/docs/api`, api.md becomes a short pointer
    (manuals and blog posts link to it), the "being built up" notes in the
    page's introduction and in `ApiSpec` go, a test makes sure that every API
    route is described.

- **API bugs found while describing the routes (#797b)**, 2026-12-30:
  - **#801** The pagination links of `GET /jsonapi/personas` lead to
    `/jsonapi/users` (`api_user_url` in `PersonaController.index/3`).
  - **#802** `GET /jsonapi/personas/:id` counts only the persona's own gigs
    for its pagination links, but lists the gigs of its delegators too: on dev
    a persona with 2 own and over 600 delegated gigs has one page and no
    `next`.
  - **#803** The same response lists a podcast once per engagement in
    `relationships.podcasts`, so it can occur several times.
  - **#804** Decide which attributes of a persona the public endpoints
    should return.
  - **#805** IDs sent as JSON numbers end in a 500 in the toggles of gigs and
    delegations and in the persona redirect (`String.to_integer/1`). The docs
    offer form data only there. Once fixed, add JSON.
  - **#806** Changing a persona with a `pid`, `name`, `email` or `description`
    over 255 characters ends in a 500 instead of a 422
    (`Persona.user_changeset/2`).
  - **#807** `POST /jsonapi/pan/gigs/toggle` can't handle a persona with
    several gigs in the episode (`Repo.get_by` in `Gig.proclaim/3` raises):
    306 such cases among claimed personas on dev. Found by reading the code.
  - **#808** Claiming a persona without an email address answers "You are not
    a manifestation of both of this personas."

- **#791 Bigger dependency jumps** (2026-12-30), deferred; read the
  changelogs first: ecto/ecto_sql 3.15, bcrypt_elixir 4.0, y_ex 0.16,
  gettext 1.1, eqrcode 0.3, test_server 1.0, topbar 3.0.

- **#708 `mix credo --strict` findings.** 2 refactoring opportunities, 153
  code readability issues, 51 software design suggestions (2026-11-20);
  plain `mix credo` is clean on the files touched by #705. To be tackled
  separately.
