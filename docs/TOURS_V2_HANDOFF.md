# 360 Tours v2 Phase 1 — 360Ghar main app

[Draft PR #42](https://github.com/360ghar/360-ghar-app/pull/42) · [Implementation plan](plans/2026-12-17-tours-v2-p1-app.md) · [All six repositories](https://github.com/360ghar/360-tours/blob/tours-v2/docs/TOURS_V2_HANDOFF.md)

Checkpoint on 2026-12-22. The last implementation commit here is `9d45b7d`.
Continue on `tours-v2` against `main`. Read the plan, check `git status -sb`
and `git log -5 --oneline`, and compare the local HEAD with the live PR.
Keep later edits. Update this checklist as you complete each step.

## Where to resume

The Phase 1 contract and existing property flows have regression coverage.
The independent review found a cache documentation gap. The updated
[API contract](api-contract.md) and regression test cover both storage paths.
Keep this app on Flutter 3.44.6. Only the separate Tours client moved to 3.50.

- [x] Refresh API fixtures and exercise the media gallery, linked tour,
      external fallback and owner link, including large property IDs.
      The existing owner card can still open capture for a linked property.
- [x] Fix test timing for favourite writes and cached assistant pages.
      Exercise SQLite work before assertions and teardown.
- [x] Verify that guest Explore can cache a complete response with tour
      ID and cover. Stored model snapshots omit both fields. A no-store
      response clears prior data. See [contract tests](../test/contract/response_contract_test.dart)
      and [property tests](../test/features/property_details/presentation/views/property_details_view_test.dart).
- [ ] Check the fixtures after any backend contract change. Recheck
      owner routing when the Tours web creation flow is complete.
      Keep the existing deep-link parser.
- [ ] Run `flutter pub get --enforce-lockfile`, `flutter analyze --no-pub`
      and `flutter test --no-pub --coverage` with 3.44.6. Check coverage
      against the repository threshold. Keep credentials and signing files local.
- [ ] Check on-device routing and native playback with the owner.
      Recheck cached tour availability when Phase 2 revokes public media.

## Evidence

Local analysis passed. The Linux run passed 3,677 tests with one skip.
Coverage was 18,060 of 19,467 lines (92.77%). GitHub lint and the Android
build passed on `9d45b7d`. Maestro reported success but skipped device
execution because secrets were unavailable. WellMerged reported failure.
Inspect the jobs and checks again on the latest commit.

Apple push notifications, macOS image comparisons, installed links and
the native viewer are NOT-RUN. They need Apple tooling or a physical
device. Store distribution requires separate approval.

## Before merge

- [ ] Check GitHub Actions, external checks and review threads on the latest commit.
      Resolve defects with regression tests. Record the reason for any rejected finding.
      A draft can skip automated review. Request review when the work is ready.
- [ ] After all Phase 1 work, rerun the checks independently and send the results
      to the maintainer of `360-tours/docs/VERIFICATION_LOG.md` for the phase report.
- [ ] Wait for [backend #68](https://github.com/360ghar/360ghar-backend/pull/68) and its production checks.
- [ ] Obtain approval for this merge at the reviewed commit. This branch requires code owner
      approval. Get separate permission before any admin override.
      Keep live service calls, deployments and store actions out of local tests.
