# Backlog

Open work items and pending design decisions, kept here (rather than only in
Claude's per-machine memory) so they survive across computers. Last synced
2026-11-05.

---

## Open backlog items

### Miscellaneous open items

- **#768 API docs as OpenAPI 3, generated from code** (2026-12-19): the API
  documentation (`pages/api.md` in the qed site
  `/daten/DATA/rust/sites/blog.panoptikum.social`) has drifted from the
  code; replace it with an OpenAPI 3 spec. Decided (#777–#781):
  - Format OpenAPI 3 (not Swagger 2.0 / phoenix_swagger).
  - Generated with `open_api_spex` next to the controller actions, not a
    hand-written file; tests check API responses against the schema
    (`OpenApiSpex.TestAssertions`), so the docs can't drift silently.
  - Request validation with `CastAndValidate` is not part of this; it
    changes the API's behaviour and needs its own decision.
  - The app serves the spec (e.g. `/jsonapi/openapi.json`); the viewer
    (Swagger UI, Redoc or Scalar, still to choose) is self-hosted, no CDN
    (CSP, no third-party loads); api.md links to it.
  - Start with a pilot: `POST /users` (incl. `bot_check`) and podcasts GET,
    with the test check, to see the effort for the JSON:API envelopes before
    all 69 routes in 22 controllers.
  - Finding that triggered it:
  - **#767** `POST /jsonapi/users` requires `bot_check` with the string `"42"`,
    and the docs don't mention it. The API controller
    (`lib/pan_web/api/controllers/user_controller.ex`, `create/3`) uses the
    shared `User.registration_changeset/2`; the "42" question went into that
    changeset on 2019-05-21 (`dcd3d5b8` "too many spam bot accounts
    created..."), so API sign-ups without it have failed with 422 since then.
    A JSON integer `42` fails too (the check compares with the string `"42"`).
    `bot_check` stays in the API; it goes into the documentation.

- **#708 `mix credo --strict` findings.** 2 refactoring opportunities, 153
  code readability issues, 51 software design suggestions (2026-11-20);
  plain `mix credo` is clean on the files touched by #705. To be tackled
  separately.
