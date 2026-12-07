# Architecture — Hafız Kardeşim

> Owned by the architect (Claude). Implementers (Gemini / Jules) read this, but do not edit it.
> Detailed history and current state: `CLAUDE.md` (Turkish).

## Purpose
Help people memorise and revise the Qur'an by reciting to the app, alone or with a teacher. Free, no ads.

## Platforms and technology
- Flutter (Android + iOS).
- Firebase Auth / Firestore / Crashlytics, project shared with Hatim Kardeşim (accounts are shared).
- On-device Arabic speech recognition (zipformer models from Hugging Face, non-commercial licence).
- Cloudflare Worker for push notifications.

## Repository layout
- `lib/` app code (screens, hafiz logic, services, widgets).
- `assets/` Qur'an text/data, fonts, audio.
- `firebase/` shared rules + tests + hosting.
- `cloudflare/` notification worker.
- `tool/` CI and store scripts.
- `store/`, `app-store/` store material.

## Data and backend
- Shared Firebase project with Hatim Kardeşim; Firestore rules live here in `firebase/` and are deployed by `kurallar.yml` after tests.
- Sign-in / sign-up texts must be specific to Hafız Kardeşim even though accounts are shared.

## Build and release
- Builds on the 1st and 15th of each month (`derle.yml`), or on `main` pushes to app code. The owner wants a build every 1–2 weeks, not on every change.
- Play upload through `play-yukle.yml` (manual). iOS through `ios-yayin` / `asc-gonder` branches.

## Product requirements (must not regress)
- Ezber Oku (recite mode) is fast and real-time. Unread words are never shown. A correctly read word is never counted as a mistake. Fast (hadr) reading must not produce mistakes. Repeats and self-corrections are tracked.
- The reading page is plain white; nothing is drawn over the letters. Basmala always visible. Smooth scrolling; reading moves to the next surah automatically.
- Teacher–student matching is only female–female or male–male. Abuse reports exist and admins can see them.
- Back gesture goes step by step to the main menu; on the main menu ask "Uygulamadan çıkılsın mı?". iPhone has a back arrow at the top.
- Sudais is not among the reciters.
- Design: dark navy and silver.

## Decisions
- Accounts shared with Hatim Kardeşim through one Firebase project.
- Free GitHub Actions builds; repository public for now.

## Workflow: architect → implementer
1. The owner tells Claude what they want (in Turkish).
2. Claude updates this file if the design changes and opens small GitHub issues labelled `gemini-task` (in English).
3. The owner asks Jules / Gemini to implement an issue. The implementer works on a `gemini/...` branch and opens a pull request.
4. Claude reviews the PR against the issue, `AGENTS.md` and this file. The owner merges only after review.
5. Merging to `main` may start builds or store uploads (see "Build and release"); version bumps and releases are done deliberately, not inside feature PRs.
