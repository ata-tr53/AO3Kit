# AO3Kit

[![release](https://img.shields.io/github/v/release/ata-tr53/AO3Kit)](https://github.com/ata-tr53/AO3Kit/releases)
[![license](https://img.shields.io/github/license/ata-tr53/AO3Kit)](LICENSE)
[![](https://img.shields.io/endpoint?url=https%3A%2F%2Fswiftpackageindex.com%2Fapi%2Fpackages%2Fata-tr53%2FAO3Kit%2Fbadge%3Ftype%3Dswift-versions)](https://swiftpackageindex.com/ata-tr53/AO3Kit)
[![](https://img.shields.io/endpoint?url=https%3A%2F%2Fswiftpackageindex.com%2Fapi%2Fpackages%2Fata-tr53%2FAO3Kit%2Fbadge%3Ftype%3Dplatforms)](https://swiftpackageindex.com/ata-tr53/AO3Kit)
![POST Tests](https://img.shields.io/endpoint?url=https://gist.githubusercontent.com/ata-tr53/273069558485e5e10c029c26d4f927df/raw/ao3kit-post-health.json)
![Parser Tests](https://img.shields.io/endpoint?url=https://gist.githubusercontent.com/ata-tr53/273069558485e5e10c029c26d4f927df/raw/ao3kit-parser-health.json)
[![CI (macOS)](https://github.com/ata-tr53/AO3Kit/actions/workflows/ci-macos.yml/badge.svg)](https://github.com/ata-tr53/AO3Kit/actions/workflows/ci-macos.yml)
[![CI (Linux)](https://github.com/ata-tr53/AO3Kit/actions/workflows/ci-linux.yml/badge.svg)](https://github.com/ata-tr53/AO3Kit/actions/workflows/ci-linux.yml)
[![CI (Android)](https://github.com/ata-tr53/AO3Kit/actions/workflows/ci-android.yml/badge.svg)](https://github.com/ata-tr53/AO3Kit/actions/workflows/ci-android.yml)

A modern, Swift 6 native client library for [Archive of Our Own (AO3)](https://archiveofourown.org), built with strict concurrency (`ApproachableConcurrency`), structured caching with provenance (`AO3Loaded`), lazy `AsyncSequence` pagination, proactive rate limiting (with status-based slowdown and `Retry-After` backoff), and full route coverage.

> **Disclaimer:** AO3Kit is an unofficial, independent library and is not affiliated with, endorsed by, or maintained by the Organization for Transformative Works (OTW) or Archive of Our Own.

## Features

* **16 Typed API Scopes** on `AO3Client` covering reading, comments, kudos, bookmarks, search, discovery, skins, community moderation, authoring CRUD, account management, site info, images, and system status—with unified parameter labels and full DocC documentation.
* **Swift 6 Concurrency:** Full `Sendable` conformance across models, drafts, parsers, and API scopes with `async`/`await`, lazy `AO3PageSequence` streaming, and last-waiter task cancellation.
* **Resilient Networking:** Automatic CSRF token management, `429`/`503` `Retry-After` backoff with configurable `maxAutomaticRetryAfter` fast-fail, exponential retry for `GET` requests, in-flight request deduplication, typed HTTP errors (`AO3ClientError`), and optional request culling during OTW outages.
* **Multi-Layer Caching & Provenance:** Schema-versioned memory/disk `AO3Cache` with `AO3Loaded<Value>` (`source`, `cachedAt`, `isFromCache`) and `AO3ImageStore` with AO3 host restriction enabled by default (`restrictImagesToAO3Hosts: true`).
* **URL Dissection & Routing:** `AO3Client.dissect(url:)` recognizes all AO3 mirror domains and maps AO3 web URLs into strongly typed `AO3Endpoint` values.

## Requirements

* Swift 6.2+
* iOS 18.0+ / macOS 15.0+ / watchOS 11.0+ / tvOS 18.0+ / visionOS 2.0+ / Linux / Android

## Installation

Add `AO3Kit` to your `Package.swift` dependencies (pin to minor versions during `0.x`):

```swift
dependencies: [
    .package(url: "https://github.com/ata-tr53/AO3Kit.git", .upToNextMinor(from: "0.5.1"))
]
```

Then add `"AO3Kit"` to your target's dependencies:

```swift
.target(
    name: "YourApp",
    dependencies: ["AO3Kit"]
)
```

## Quick Start

### Create a Client

```swift
import AO3Kit

let client = AO3Client(
    userAgent: AO3UserAgent(
        appName: "MyReaderApp",
        appVersion: "1.0",
        contact: "https://example.com/contact"
    )
)
```

Always identify your app with a custom `AO3UserAgent` so AO3's volunteer operators can reach you if needed (in `DEBUG` builds, `AO3Client` logs a one-time warning when `AO3UserAgent.default` is used). For production apps, you can also use `AO3Session.makeDefault(...)` or `AO3Session.makeEphemeral(...)` for custom timeouts and isolated cookie storage (or `AO3Session.makeMock { ... }` in tests), select an official AO3 mirror via `host:` / `@Observable` `client.host` (`AO3Host.usableHosts`), adjust `maxAutomaticRetryAfter` (defaults to `30` seconds before failing fast with `.rateLimited(retryAfter:)`), or pass `restrictImagesToAO3Hosts: false` to allow non-AO3 image hosts (defaults to `true`, restricting `client.images` to AO3 hosts). `bypassAdultBlock` is `@Observable` and defaults to `false` (clearing any stale `view_adult` cookie); pass `bypassAdultBlock: true` or enable it after the user consents to adult content.

### Fetch a Work and Its Chapters

Cached read endpoints return `AO3Loaded<Value>`, exposing both `.value` and `.source` (`.network` or `.cache(cachedAt:isStale:)`):

```swift
let loadedFic = try await client.works.metadata(for: 12345678)
let fic = loadedFic.value
let chapters = try await client.works.allChapters(for: fic).value
let epub = try await client.works.download(fic, format: .epub)
```

### Search, Filter & Paginate Works

```swift
var filter = AO3WorkSearchFilter(
    fandoms: ["Original Work"],
    rating: .teenAndUpAudiences,
    sortColumn: .kudos
)
filter.complete = true
filter.excludedRatings = [.explicit]
filter.excludedTags = ["Major Character Death"]

// Single page
let searchPage = try await client.search.worksPage(filter: filter, page: 1).value

// Bulk fetch with an explicit page limit (.pages(n) or .unlimited)
let topWorks = try await client.works.all(
    from: .tag(name: "Fluff", filter: filter),
    maxPages: .pages(3)
).value

// Or stream pages lazily with AsyncSequence (stops immediately on break or cancellation)
for try await page in client.works.pages(from: .tag(name: "Fluff", filter: filter)) {
    print("Page \(page.value.currentPage)/\(page.value.totalPages): \(page.value.items.count) works")
    if page.value.currentPage >= 3 { break }
}
```

### Authenticate & Interact

```swift
try await client.account.login(username: username, password: password)

// Leave kudos (.left or .alreadyLeft), bookmark, or comment
let kudosResult = try await client.kudos.leave(on: fic)
let bookmarkID = try await client.bookmarks.create(
    for: fic,
    draft: AO3BookmarkDraft(notes: "Loved this!", isRec: true)
)
let commentID = try await client.comments.post(
    on: fic,
    content: "Great chapter!",
    as: .pseud(name: pseudName)
)

// Fetch reading history & inbox
let markedForLater = try await client.account.historyPage(showMarkedForLater: true).value
let inbox = try await client.account.inboxPage().value
```

### Dissect AO3 URLs & Monitor Status

```swift
if let url = URL(string: "https://archiveofourown.org/works/12345678") {
    let endpoint = AO3Client.dissect(url: url)
    // .work(id: 12345678, route: .main)
}

let status = try await client.status.currentStatus()
```

## API Scopes Overview

| Scope | Description |
| --- | --- |
| `client.works` | Work metadata, chapters, full works, downloads, hit counts, external works, and Work/Chapter CRUD (post, edit, edit tags, post draft, delete, import, single/batch/pseud-scoped orphan, reorder). |
| `client.comments` | Polymorphic comment reading, authenticated & guest posting (`AO3CommentAuthor`), replies, editing, deleting, moderation (freeze/unfreeze, spam/ham, approve/reject), and unreviewed queues across works, chapters, admin posts, threads, and tags. |
| `client.kudos` | Paginated kudos lists (`page`, `all`, `pages`) and leaving kudos (`AO3KudosResult`) across works and AO3 Admin Posts. |
| `client.bookmarks` | Paginated & streamed bookmarks (user, pseud, collection, tag, global recent, filtered), short bookmark previews across works/series/external works, single bookmark fetch, external-work bookmarking, CRUD, and adding bookmarks to collections. |
| `client.users` | Public user profiles, pseuds, user & pseud series, and user collections. |
| `client.collections` | Collection profiles, subcollections, browsing, open challenges, fandoms, tags, people/participants, prompts/requests, and join/leave. |
| `client.series` | Series metadata, edit, delete, orphan, work reordering, and co-creatorship removal. |
| `client.search` | Works, bookmarks, tags, and people search (single-page, bulk, and `AsyncSequence`) plus all 21 AO3 autocomplete endpoints. |
| `client.tags` | Canonical tag details (parents, synonyms, metatags, subtags, children) and Tag Atom feeds. |
| `client.browse` | Top-level media categories, fandom directories, unassigned fandoms, and supported languages. |
| `client.news` | AO3 Admin Posts (news and announcements). |
| `client.skins` | Public and user site/work skins (paginated & streamed listing, details/CSS, preview, set/unset, and custom skin CRUD). |
| `client.account` | Auth/session, inbox, history/marked-for-later, subscriptions (typed targets, filtering, ID deletion), muted/blocked users, favorite tags, preferences, profile & pseuds CRUD, drafts, collected works, related works, co-creator requests, gift accept/refuse, collection item invites, challenge dashboard (signups, assignments, claims, tag sets, nominations), credentials/password reset, and personal friend invitations. |
| `client.site` | Public invitation queue (`requestInvitation`, `inviteQueueStatus`), FAQ categories & pages, known issues, static pages (ToS, Privacy, About, etc.), abuse reports, and support requests. |
| `client.images` | Fetching and memory/disk caching for avatars, icons, and embedded images (restricted to AO3 hosts by default). |
| `client.status` | OTW/AO3 operational status, uptime history, and recent incidents from [otwstatus.org](https://www.otwstatus.org). |

## Testing & Verification

* **Package Unit & Integration Tests (`AO3KitTests`):** Run locally via `swift test` and on macOS/Linux CI, covering URL recognition and dissection, cache key safety and schema versioning, task deduplication, rate-limiter backoff/fast-fail, and end-to-end `AO3Client` flows using `AO3Session.makeMock`.
* **Continuous Parser Health Checks:** To keep the SwiftPM package lightweight without bundling static HTML snapshots, `AO3Kit`'s HTML parsers are continuously verified by a separate automated test harness. Whenever `AO3Kit` or AO3's open-source Rails codebase (`otwarchive`) updates relevant view/helper templates, the harness builds records using `otwarchive`'s own factories, renders real HTML pages, parses them with `AO3Kit`, and asserts every extracted field against ground-truth expectations—updating the **Parser Tests** badge above and opening an issue automatically on any mismatch.
* **Live POST Action Verification:** Alongside the parser suite, the harness boots an isolated local `otwarchive` server with real Rails CSRF protection and strict strong-parameter checks enabled, then runs end-to-end `AO3Client` write flows (authentication, kudos, bookmarks, comments & moderation, subscriptions, favorite tags, history, blocks/mutes, preferences, profile & pseuds, skins, collections, inbox, works/chapters/series CRUD, and invitations)—updating the **POST Tests** badge above and filing a separate issue if any route, token, or parameter contract changes.

## Responsible Use

Archive of Our Own is a non-profit, volunteer-run archive maintained by the Organization for Transformative Works (OTW). When building with `AO3Kit`:

* **Identify your app:** Pass a descriptive `AO3UserAgent(appName:appVersion:contact:)` on `AO3Client.init` rather than relying on the generic default.
* **On-device personal use only:** Keep requests on the user's device—do not use `AO3Kit` for bulk scraping, data mining, or re-hosting AO3 works on a backend server.
* **Respect rate limits:** Leave proactive rate limiting and `Retry-After` backoff intact, and use `AO3Cache` thoughtfully rather than polling AO3 repeatedly.

## Privacy & Network Transparency

`AO3Kit` bundles an Apple Privacy Manifest (`Sources/AO3Kit/PrivacyInfo.xcprivacy`) and includes zero telemetry or tracking. See [PRIVACY.md](PRIVACY.md) for the full list of contacted domains (`archiveofourown.org`, `otwstatus.org`, and optional third-party image hosts) and local caching/cookie behavior.

## License

MIT - See [LICENSE](LICENSE) for details.
