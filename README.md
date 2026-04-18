# NameSpark Lite

A small full-stack slice of the ProMom product: the user picks filters
(gender, origin, starting letter), taps **Find names**, and the backend
returns a ranked list of seeded baby names. Tapping a row opens a detail
screen where the user can save or unsave a favorite. Favorite state
round-trips cleanly back to the results list.

This repository is my implementation of the ProMom interview starter
kit. The starter shipped with scaffolded DTOs, routes, view
controllers, and TODO markers; this branch fills in the behavior end
to end.

---

## Run

### Backend

```bash
cd backend
npm install
npm run start:dev
```

The server listens on `http://localhost:3000`. The iOS `Info.plist`
opts in to local networking via `NSAllowsLocalNetworking`, so the
simulator can reach it without extra configuration.

Health check:

```bash
curl http://localhost:3000/v1/health
# {"status":"ok","service":"promom-interview-backend"}
```

### iOS

```bash
cd ios
open ProMomStarter.xcodeproj
```

Run on any modern iPhone simulator. The app points at
`http://localhost:3000` by default; to run on a physical device,
update [`ios/ProMomStarter/App/Environment.swift`](./ios/ProMomStarter/App/Environment.swift).

### Tests

Backend (Jest, 16 targeted tests):

```bash
cd backend
npm test
```

iOS (XCTest, 7 targeted tests):

```bash
cd ios
xcodebuild test \
  -project ProMomStarter.xcodeproj \
  -scheme ProMomStarter \
  -destination 'platform=iOS Simulator,name=iPhone 16'
```

---

## API

All routes are versioned under `/v1`.

| Method | Path | Body | Returns |
|---|---|---|---|
| `GET` | `/health` | — | `{ status, service }` |
| `POST` | `/name-spark/search` | `SearchNameSparkDto` | `NameSearchResult[]` |
| `GET` | `/names/:id` | — | `NameDetail` (404 if missing) |
| `PATCH` | `/names/:id/favorite` | `{ isFavorite: boolean }` | `NameDetail` |

### Search DTO

```ts
{
  gender?: 'girl' | 'boy' | 'unisex'
  origins?: Array<'arabic' | 'hebrew' | 'latin' | 'japanese'> // max 4
  startingLetter?: string  // single character, auto-uppercased server-side
  limit?: number           // 1..10, default 10
}
```

The global `ValidationPipe` runs with `whitelist: true` and
`forbidNonWhitelisted: true`, so unknown keys return a `400`.

### Ranking (deterministic and explainable)

The server scores every seed name additively against the request, then
sorts by score desc with a stable tie-breaker.

| Signal | Points |
|---|---|
| Starting letter matches (case-insensitive) | **+50** |
| Name's origin is in the requested origins | **+30** |
| Exact gender match | **+20** |
| Requested gender is `girl`/`boy` and the name is `unisex` | **+10** (partial) |

- A request with all three filters matched can score up to **100**.
- Tie-breaker: alphabetical by `name`, then by `id`, so the order is
  identical across runs and processes.
- If no filters are provided, every result scores `0` and the default
  limit of 10 still applies, sorted alphabetically.
- A strict `gender: 'unisex'` request does **not** match `girl`/`boy`
  names; the partial credit only runs one direction.

The formula is intentionally boring and easy to explain out loud. No
randomness, no weights tuned against the seed, no hidden bias.

---

## iOS architecture

- **UIKit** only. No SwiftUI.
- **MVVM + coordinator**. `AppCoordinator` owns navigation and wires
  the favorite callback from the detail view model back into the
  results view model.
- **Delegate pattern** for view model → view controller updates
  (`NameSparkViewModelDelegate`, `NameDetailViewModelDelegate`), which
  is already what the starter chose. No Combine, no SwiftUI, no third-
  party libraries.
- **`async`/`await`** via `URLSession.data(for:)`. Each view model
  keeps a `Task` handle so an in-flight request can be cancelled when
  the user starts a new one or tears the screen down.
- **State in sync**. A favorite toggled on the detail screen updates
  the detail view model from the server response (pessimistic), then
  fires `onFavoriteUpdated(NameDetail)`. The coordinator forwards
  that into `NameSparkViewModel.applyFavoriteUpdate`, which replaces
  the matching row in the results list.

### Saved mode

The results screen has a **Saved only** toggle in the section header.
When on, the table shows only favorited rows and the section label
shows a running saved count. This satisfies the README's
"simple saved mode" option without adding a separate tab.

---

## Tradeoffs and known limitations

1. **Pessimistic favorite update.** The favorite button shows a
   spinner while the PATCH is in flight and the UI flips only after
   the server responds. This is simpler than an optimistic update and
   the endpoint is fast enough (in-memory) that the latency isn't
   user-visible. An optimistic version would be a 10-line change but
   needs an explicit rollback path on failure.

2. **In-memory persistence.** The service holds one copy of the seed
   per process. Restarting the server resets favorites. The seed
   starts with three pre-favorited names (Layla, Eden, Mila) so the
   "Saved only" toggle is demoable immediately.

3. **Coordinator holds a weak reference to the results view model.**
   If the results screen is ever popped while a detail screen is
   active, a favorite update from detail is silently dropped. In the
   current navigation stack this cannot happen, but it's worth
   calling out for future growth.

4. **Unisex partial credit is asymmetric on purpose.** A request for
   `girl` can surface `unisex` names (partial credit), but a request
   for `unisex` returns only true unisex names. The alternative
   (treating unisex as a wildcard both ways) made "show me unisex"
   return the whole dataset, which isn't what the filter communicates.

5. **`#if DEBUG` seam in the view model.** I added a
   `stateForTesting` computed property so tests can seed results
   without routing through `findNames`. It's guarded by `#if DEBUG`
   and stripped from release builds. The alternative (making `state`
   settable) weakens the public API for every caller.

6. **No persistence of last filters.** The bonus task was deprioritized
   to keep the core flow coherent. Adding it would be ~20 lines with
   `UserDefaults` and a `Codable` snapshot of the filter state.

7. **No iPad / landscape polish.** The layout uses a vertical stack
   in a table header and works on all phone-class sizes. iPad
   regular-size classes would benefit from a split view, but that's
   out of scope.

8. **Error copy is generic.** Network errors surface a single
   "Search failed. Please try again." message rather than inspecting
   offline-vs-server-5xx-vs-parse and showing tailored copy. For a
   3–4h slice this is a deliberate scope cut.

---

## Where AI was used, validated, and rewritten

I used an AI assistant (Claude / Cursor) throughout this assignment.
Below is a concrete accounting, with validation notes.

### Used and kept as-is

- **Scaffolding the ranking formula's points (50/30/20/10).** I asked
  the assistant to propose a deterministic additive scoring scheme.
  The first suggestion collapsed to a 1/2/3 weighting, which made
  ties common; I asked for a wider spread that also maps to a 0–100
  badge. The final weights are mine; the assistant helped me converge
  quickly.
- **The `Task` cancellation pattern** in
  [`NameSparkViewModel.findNames`](./ios/ProMomStarter/Features/NameSpark/NameSparkViewModel.swift)
  and the twin pattern in the detail view model. This is a well-known
  Swift async idiom; the assistant wrote a clean version and I
  validated it by reading through `try Task.checkCancellation()` and
  `Task.isCancelled` behavior against Apple's docs.

### Used, then rewritten or rejected

- **The assistant initially suggested `NotificationCenter` for
  propagating favorite updates** from the detail screen back to the
  results screen. I rejected that because the coordinator already
  scaffolded a `onFavoriteUpdated` callback, which is a tighter
  contract and avoids global broadcasting. The final implementation
  uses the coordinator seam the starter pointed at.
- **The assistant's initial gender-matching logic** treated `unisex`
  as matching any request, including `unisex` itself being satisfied
  by any name. I rewrote `genderMatches` so the "unisex wildcard"
  only runs when the *requested* gender is `girl`/`boy`, not the
  other direction. Added a test (`does not leak unisex names into a
  strict unisex request`) to pin this behavior.
- **A first-pass test for "includes unisex as partial match"** failed
  because the default limit of 10 hid unisex results at the tail of a
  `girl`-filtered search. Instead of weakening the assertion I
  rewrote the test to check the invariant directly (no boy results
  leak in) and added a separate ordering test (`scores exact gender
  matches above unisex partial matches`).

### How I validated AI output

- Every method has either a unit test asserting its observable
  behavior or a live `curl` check in the README history. The
  ranking formula is test-covered in 4 directions (filter, order,
  tie-breaker, determinism).
- I ran the backend against real HTTP and confirmed validation
  errors, 404s, and favorite persistence end to end, not just the
  happy path.
- I read every AI-produced file before committing. No file was
  committed sight-unseen.

---

## What I would refactor next

1. **Extract the ranking formula into its own module.** Right now it's
   two private methods on `NameSparkService`. As soon as a second
   scoring strategy is needed (language preference, popularity
   weighting, A/B test), it should become an injectable
   `NameScorer` protocol with a `ScoredName` type.

2. **Replace the delegate with an async stream.** The MVVM + delegate
   setup works but requires the view model to call
   `delegate?.nameSparkViewModelDidUpdate(self)` after every mutation.
   A `AsyncStream<State>` (or `@Observable` on iOS 17+) would remove
   that duplication. I kept the delegate because it matches the
   starter shape.

3. **Type the error responses.** The backend returns Nest's default
   error shape (`{ message, error, statusCode }`), but the iOS client
   decodes success shapes only and surfaces raw status codes on
   failure. A small `APIErrorEnvelope` on both sides would let the
   client show server-sourced copy instead of a generic string.

4. **Persist favorites server-side to disk.** A single
   `fs.writeFileSync` on mutation (guarded behind a feature flag)
   would let the demo survive restarts without pulling in a real
   database.

5. **Move the `#if DEBUG` test hook behind a protocol.** Rather than
   `stateForTesting` on the view model, expose a narrow
   `SearchResultsStore` seam that both production and test code go
   through. Overkill for the current scope but healthier at any
   scale.

---

## Skipped tasks

- **Bonus: persist last selected filters.** Deprioritized to finish
  the core flow with tests and a clear README. Would add
  `UserDefaults.standard.set(try? encoder.encode(request), forKey:)`
  on submit and decode it in `NameSparkViewModel.viewDidLoad`.
- **Detail-screen retry button.** An error currently shows a message
  view; the user has to pull back and re-open. A retry button would
  be ~10 lines but wasn't on the critical path.
- **End-to-end tests.** The backend has service-level tests and the
  iOS side has view-model tests. An e2e test booting Nest with
  supertest would be a nice addition but is out of scope.

---

## Commits on this branch

Each milestone is one commit, themed so a reviewer can read the PR
diff linearly:

1. `feat(backend): implement name-spark service with deterministic ranking`
2. `test(backend): cover search ranking, filtering, and favorite mutation`
3. `feat(ios): wire NameSpark search flow to the backend`
4. `feat(ios): load name detail and support favorite mutation`
5. `feat(ios): propagate favorite updates and surface saved state`
6. `test(ios): cover search happy path, failure, and favorite sync`
7. `docs: document run steps, ranking formula, and AI usage`
