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
  `lib/pan_web/api/api_spec.ex` and `schemas.ex`. Still open:
  - The other 62 routes; actions without a description are marked
    `operation :name, false` in the user, podcast and category controllers.
  - Choose the viewer (Swagger UI, Redoc or Scalar): self-hosted, no CDN
    (CSP, no third-party loads); api.md then links to it.

- **#791 Bigger dependency jumps** (2026-12-30), deferred; read the
  changelogs first: ecto/ecto_sql 3.15, bcrypt_elixir 4.0, y_ex 0.16,
  gettext 1.1, eqrcode 0.3, test_server 1.0, topbar 3.0.

- **#708 `mix credo --strict` findings.** 2 refactoring opportunities, 153
  code readability issues, 51 software design suggestions (2026-11-20);
  plain `mix credo` is clean on the files touched by #705. To be tackled
  separately.
