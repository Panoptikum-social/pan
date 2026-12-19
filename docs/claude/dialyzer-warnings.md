**2026-10-19:** six warnings in feed_probe.ex, caused by HTTPoison 3.0.0 typing the async id as `reference` while hackney 4 returns a pid; left as false positives (#253, no upstream report #254, no ignore file #255). HTTPoison 3.0.1 (2026-11-13) fixed the typespec, the six are gone.

**2026-12-19 check (4 warnings):** #769 feed_probe.ex `close/1` fallback for non-pid ids was dead → removed (8333ceda). #770 podcast.ex: two `build_notification` clauses for `%HTTPoison.Error{}` were dead since b9b1516b (handle_message turns errors into strings before notify) → removed. #771 gettext.ex: opaque `Expo.PluralForms.plural_ast()` in the code `use Gettext.Backend` generates (gettext 1.0.2, expo 1.1.1); not in our code, harmless at runtime, left as is: the user expects an upstream fix.

**Why:** a "false positive" verdict can go stale after dependency updates (it took the user's doubt to recheck).
**How to apply:** re-check Dialyzer warnings after updates of the deps they involve, don't rely on an old verdict. Related: [httpoison-req-migration](httpoison-req-migration.md), [stale-ide-diagnostics](stale-ide-diagnostics.md).
