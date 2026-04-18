# ProMom Interview Assignment

Build `NameSpark Lite`, a small full-stack slice of ProMom.

Timebox: `3-4 hours`

Prioritize a coherent core flow over completeness. Land the main path cleanly before spending time on polish or bonus work.

You do not need to redesign the provided UI. Keep it simple and straightforward.
Small pragmatic UX improvements are enough.

## Goal

Finish the starter so this flow works end to end:

1. The user sets one or more preferences:
   - gender
   - origin
   - starting letter
2. The user taps `Find names`
3. The backend returns ranked seeded names
4. The user opens a name detail screen
5. The user saves or unsaves a favorite
6. The favorite state stays correct in detail and when returning to the results list

## What To Implement

Backend:
- `POST /v1/name-spark/search`
- `GET /v1/names/:id`
- `PATCH /v1/names/:id/favorite`

iOS:
- finish the filter -> results -> detail flow
- wire search to the backend
- load detail from the backend
- support favorite mutation from detail
- handle loading, empty, and error states clearly
- keep result/detail state in sync
- make saved state easy to review in the UI

A simple saved tab, saved mode, or clearly surfaced saved state in results is acceptable.

Already included:
- seeded sample data
- working `GET /v1/health`
- NestJS route and DTO scaffold
- UIKit screen shell and navigation shell
- API client and model types
- TODO markers in the main unfinished areas

## Constraints

- Use `UIKit`, not SwiftUI
- Use `NestJS`, not plain Express
- In-memory persistence is fine
- Keep the search behavior server-driven
- Keep the ranking logic deterministic and easy to explain
- AI usage is allowed and encouraged

## Submission

Create a Public GitHub repository from this starter and submit:
- the repository URL
- an open pull request from your implementation branch into your repository's default branch
- at least one targeted test


Your submission `README` should briefly cover:
- local run instructions
- tradeoffs and known limitations
- where AI was used
- how AI output was validated
- where AI output was rewritten or rejected
- what you would refactor next
- any skipped tasks, along with the reasons

## Bonus (optional)

Only consider this if the core flow is complete.

- persist the last selected filters on iOS and restore them on next launch


## What We Evaluate

- UIKit structure and runtime correctness
- NestJS structure and API design
- filter/results/detail state-management decisions
- code clarity and maintainability
- error handling and edge-case thinking
- pragmatic scope management
- AI maturity and validation discipline

## Prerequisites

- a recent LTS version of Node.js
- Xcode with iOS Simulator support

## Run

Backend:

```bash
cd backend
npm install
npm run start:dev
```

iOS:

```bash
cd ios
open ProMomStarter.xcodeproj
```

Start the backend before launching the app.

The default iOS host is `http://localhost:3000`, so the simplest path is to run in the Simulator. If you want to use a physical device, update [Environment.swift](./ios/ProMomStarter/App/Environment.swift).
