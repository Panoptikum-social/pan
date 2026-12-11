# Backlog

Open work items and pending design decisions, kept here (rather than only in
Claude's per-machine memory) so they survive across computers. Last synced
2026-11-05.

---

## Open backlog items

### Miscellaneous open items

- **The sign-up bot filter from akrasia** (from akrasia #31, 2026-12-04):
  replace pan's "42" question on the sign-up form with akrasia's bot filter.
  The user decided this for pan: "later the same for pan". The model to copy is
  the sibling repo `../akrasia`, `lib/akrasia_web/live/user_live/registration.ex`,
  with tests in `test/akrasia_web/live/user_live/registration_test.exs`. It works
  like this:
  - Honeypot: a text field `name="website"` sits outside the `user[...]` params,
    in a `<div class="hidden" aria-hidden="true">` with `tabindex="-1"` and
    `autocomplete="off"`. People don't see it; bots tend to fill it in.
  - Minimum fill-in time: `mount` stores `System.monotonic_time(:millisecond)`.
    A submit that comes sooner than `config :akrasia, :signup_min_seconds`
    (default 3) counts as a bot. `config/test.exs` sets it to 0; the bot-filter
    tests set it explicitly.
  - A suspected bot gets exactly the same answer as a person: the same flash,
    the same redirect. It gets no account and no mail, so it learns nothing.
  - In akrasia the check runs before a per-IP rate limit on sign-up mails
    (`Akrasia.RateLimit`, Hammer, #33). Whether pan wants that limit too is a
    separate question.
  Pan's sign-up form and flow differ from akrasia's (akrasia uses magic links,
  phx.gen.auth 1.8). Look at pan's form first and ask the user how to fit the
  filter in.

- **The privacy page cites TKG 2003** (from akrasia #91, 2026-12-04): the
  Austrian TKG 2003 was replaced by TKG 2021. Pan's privacy page lives in the
  static site repo `/daten/DATA/rust/sites/blog.panoptikum.social`, not in the
  pan app: `pages/privacy.md` ("DSGVO, TKG2003") and `pages/privacy.de.md`
  ("DSGVO, TKG 2003"). Use the wording from informatom.com
  (`/daten/DATA/rust/sites/informatom.com/pages/datenschutz.md`), which the user
  takes as the model: "DSGVO, DSG, TKG 2021". For things stored only at the
  user's request, informatom.com and akrasia add "(§ 165 Abs. 3 TKG 2021)".
  Change both languages.

- **Revisit the category merge (next days, from 2026-10-21).** The mapping
  table (1c6a0807, Mappings tab on /admin/categories/merge, 34 old Apple
  names seeded) went to prod 2026-10-21, with the stray merges there. Check
  whether old names still come back while the monthly metadata refresh runs
  through the podcasts (rotation until about 2026-11-21), and merge any new
  strays (sub before parent, so the mapping gets the name feeds use).
  Last check 2026-11-18 (next: any id above 2857).

- **#708 `mix credo --strict` findings.** 2 refactoring opportunities, 153
  code readability issues, 51 software design suggestions (2026-11-20);
  plain `mix credo` is clean on the files touched by #705. To be tackled
  separately.

### Later dependency updates (waiting for an upstream fix)

- **#715 idna CVE: EEF-CVE-2026-117678 (MEDIUM)** in idna 7.1.0: punycode
  labels are decoded before the 63-octet length check, so a long `xn--`
  label costs super-linear CPU. Fixed only in idna 8.0.0 (2026-11-12).
  Blocked by hackney 4.10.2 (`idna ~> 7.1.0`); hackney 4.12.x requires
  `idna ~> 8.0.0`, along with certifi 2.19, quic 3.x, webtransport 0.5.12
  and a newer h2. Deferred 2026-11-20 because hackney 4.12.2 was only one
  day old. When doing it: check that hackney 4.12 still reads
  `default_protocols` from the app env ([hackney-http2-disabled](docs/claude/hackney-http2-disabled.md)),
  run the tests, probe a few real feeds sequentially (incl. the 4 MB feed
  of podcast 3872), then `mix hex.audit` and `npm audit`.
