# Changelog

All notable changes to `AO3Kit` will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [0.5.1] - 2026-12-17

### Added
- **Paginated Kudos Lists (`client.kudos.page`, `client.kudos.all`, `client.kudos.pages` & `AO3KudosPageSequence`):** Added full pagination support for `/works/:id/kudos` and `/admin_posts/:id/kudos` (50 registered users per page), including single-page fetching via `page(for:page:fallbackStrategy:)`, multi-page collection via `all(for:maxPages:fallbackStrategy:progressHandler:)`, and lazy `AsyncSequence` streaming via `pages(for:startingAt:maxPages:fallbackStrategy:)` (`AO3KudosPageSequence`) across both `AO3KudosTarget` and `AO3Kudoable` overloads.
- **Kudos Pagination & Total Metadata on `AO3Kudos`:** Added `totalUserCount`, `currentPage`, `totalPages`, `hasNextPage`, and `totalCount` (`totalUserCount + guestCount`) to `AO3Kudos`, with backward-compatible `init` defaults and `Codable` decoding for legacy cached payloads.

### Changed
- **Dependency Update:** Raised minimum `SwiftSoup` dependency version to `2.15.0`.
- **Isolated Mock Session Rate Limiters:** Scoped `AO3Client` and `AO3StatusMonitor` to use an isolated `AO3RateLimiter()` instance whenever initialized with a mock session (`mockID != nil`), keeping `AO3RateLimiter.shared` unchanged for live sessions.
- **Version Bump:** Updated `AO3Client.version` to `0.5.1`.

### Fixed
- **Admin Post & Chapter Comments Query Parameter & URL Dissection (`AO3NewsRoute`, `AO3WorkRoute`, `AO3Client.dissect`):** Added `show_comments=true` to `AO3NewsRoute.queryItems` for `.comments(.index)` and to `AO3WorkRoute.queryItems` for `.chapters(.comments(_, .index))` so AO3 renders comment threads on admin post and nested chapter comment requests. Updated `AO3NewsRoute.dissect(remainder:queryItems:)`, `AO3WorkRoute.dissect`, and `AO3Client.dissect(url:)` to map `/admin_posts/:id?show_comments=true` and `/works/:id/chapters/:cid?show_comments=true` back to their respective `.comments(.index)` routes.
- **Kudos List HTML Parsing (`AO3Parser.parseKudos`):** Updated `AO3Parser.parseKudos(html:target:)` to match AO3's actual `/works/:id/kudos` and `/admin_posts/:id/kudos` markup—parsing pagination links, total registered user counts from `<h2 class="heading">`, and guest kudos counts from `<h3 class="heading">` (with fallback to inline `div#kudos p.kudos` blocks), and handling guest-only pages without `<p class="kudos">`. Per-page cache entries are now keyed under `manualKey: "page-\(page)"` on `target.kudosEndpoint` so leaving kudos invalidates all cached pages.

### Deprecated
- **`client.kudos.list(for:page:fallbackStrategy:)`:** Deprecated in favor of `client.kudos.page(for:page:fallbackStrategy:)` (and `client.kudos.all` / `client.kudos.pages`) to align `AO3KudosAPI` with `AO3CommentsAPI`, `AO3NewsAPI`, `AO3WorksAPI`, and `AO3BookmarksAPI`.

## [0.5.0] - 2026-12-12

### Added
- **Reactive Cache Invalidation Notifications (`AO3CacheInvalidation` & `AO3Cache.invalidations()`):** Added `AO3CacheInvalidation` (`reason`, `keys`, `endpoints`, `affects(_:)`) and a cross-platform `AsyncStream<AO3CacheInvalidation>` subscription API (`cache.invalidations()`) on `AO3Cache` that emits whenever entries are invalidated, deleted, or cleared (including cascaded `relatedEndpoints` and paginated sub-keys), without firing on writes.
- **Cache Identity on `AO3Loaded`:** Attached optional `cacheID: AO3CacheID?` and `cacheKey: String?` metadata to `AO3Loaded<Value>` (populated automatically by `AO3Client` and preserved across `map(_:)`) so consumers can match invalidation events directly against loaded results.
- **SwiftUI Invalidation View Modifiers:** Added Apple-platform `#if canImport(SwiftUI)` `View` modifiers (`onAO3Invalidation(of:in:perform:)` accepting either an `AO3Loaded<Value>?` or an `AO3Endpoint`, with `AO3Cache` and `AO3Client` overloads) built on `.task(id:)`.
- **Cache Sensitivity & Disk Persistence Policy (`AO3CacheSensitivity` & `AO3DiskCachePolicy`):** Added `cacheSensitivity` (`.public` / `.sensitive`) to `AO3Cachable` and `AO3Endpoint`, optional `sensitivity:` override on `AO3Cache.set`, and `AO3DiskCachePolicy` (`.publicOnly` default, `.all`) on `AO3CacheStrategy.diskOnly(_:)` and `.both(_:)` (keeping `.diskOnly` and `.both` static shorthands source-compatible). Under `.publicOnly`, sensitive endpoints (and any `.user` route matching `client.cachedUsername`) stay out of disk storage and `AO3Cache_Index.json`, and any previously persisted disk copy is removed if elevated to `.sensitive`.
- **Filesystem Hardening (`AO3FileProtection`):** Enforced owner-only POSIX permissions (`0700` on cache directories, `0600` on written files) and `isExcludedFromBackup = true` on Apple platforms across `AO3Cache` and `AO3ImageStore` (including after `clearAll()`), and added configurable `fileProtection:` (`.completeUntilFirstUserAuthentication` default or `.complete`) plus optional `baseDirectoryURL:` on both initializers.
- **Pluggable Disk Cache Encryption (`AO3CacheEncryptionConfig`):** Added `AO3CacheEncryptionConfig` (with separate `encryptData`/`decryptData` closures, optional deterministic `obfuscateFileName`, optional `version: String?` for clean migration/rotation eviction, `.none` default, and Apple `CryptoKit` presets via `.cryptoKit(key:obfuscateFileNames:version:)` and Keychain-backed `.cryptoKit(keychainAccount:keychainService:obfuscateFileNames:version:)` / `deleteKeychainKey(...)` defaulting to `"cryptoKit-v1"`, deriving separate AES-GCM and HMAC-SHA256 subkeys via HKDF-SHA256) to both `AO3Cache` and `AO3ImageStore`. Encrypts payloads and `AO3Cache_Index.json` on disk, keeps `DiskEntry` expiration, `encryptionVersion`, and `sensitivity` metadata readable for `purgeExpired()` and `clearSensitive()`, evicts version-mismatched/mode-mismatched/undecryptable entries cleanly, and sweeps obsolete `AO3ImageStore` disk files on startup when encryption mode or `version` changes.
- **Selective Sensitive Cache Wipe (`AO3Cache.clearSensitive()`):** Added `clearSensitive()` to `AO3Cache` to remove all `.sensitive` entries from both memory and disk (including entries persisted from prior launches) while preserving `.public` entries and emitting a `.deleted` invalidation event.
- **Session Refresh (`client.account.refreshSession()`):** Added `refreshSession()` on `AO3AccountAPI` (`GET /`) to verify active cookies and prime `cachedUsername` / `cachedCSRFToken` after adopting external sessions (such as `WKWebView` logins) or relaunching without `rememberMe`.
- **Default `User-Agent` Debug Warning:** Added a one-time `#if DEBUG` warning when `AO3Client` is initialized with `AO3UserAgent.default` on non-mock sessions, and updated `README.md` with custom `AO3UserAgent` setup and Responsible Use guidance.

### Changed
- **Renamed Comment Models & Polymorphic Parent (`AO3CommentThread`, `AO3Comment`, `AO3CommentParent`):** Renamed `AO3ChapterCommentThread` and `AO3ChapterComment` to `AO3CommentThread` and `AO3Comment` to reflect comments across works, chapters, admin posts, and tags, and replaced `AO3Comment.chapter` with `AO3Comment.parent: AO3CommentParent?` (`.chapter(AO3ChapterLink)`, `.work(id:title:)`, `.adminPost(id:title:)`, `.tag(name:)`) with page-level parent parsing on `/comments/:id` threads and backward-compatible JSON decoding for legacy `chapter` payloads.
- **Per-Client `AO3StatusMonitor` Session, User-Agent & Memory-Only Cache:** Scoped `client.status` to a per-`AO3Client` `AO3StatusMonitor` configured with the client's `session` (defaulting to `AO3Session.default`) and `userAgent`, and switched its internal status cache to `.memoryOnly` to prevent multi-client disk collisions and keep default status checks off disk.
- **Session & Host Boundary Cache Cleanup:** `AO3Client` now also clears `imageStore` on login and logout (`logout()` / `logoutFromServer()`), and clears `cache` when switching the active `AO3Host` via `client.host` or `client.setHost(_:)`.
- **Version Bump:** Updated `AO3Client.version` to `0.5.0`.

### Fixed
- **Current-User & Unclassified Cache Sensitivity:** Marked `fetchCurrentUser` (`.home` / `current_user`) explicitly `.sensitive` and failed closed to `.sensitive` for unclassified (`cacheID == nil`) URLs while logged in.
- **Email Login Username Preservation:** Prevented `login(username:password:)` from overwriting the detected AO3 username with the raw login identifier (such as an email address).
- **Default Backoff on 429/503 Without `Retry-After`:** Applied a default 5 s rate-limiter penalty when AO3 returns HTTP `429` or `503` without a `Retry-After` header.
- **Image Fetch Isolation, Redirect Enforcement, Size Cap & Rate Limiting:** Disabled cookie handling (`httpShouldHandleCookies = false`) on image requests, enforced `restrictImagesToAO3Hosts` across HTTP redirects and final response URLs, imposed `AO3RateLimiter` backoff on `429`/`503` AO3 image responses, and added a configurable `maxImageBytes` cap (default `25 MB`) on `AO3Client.init`.
- **Interstitial Detection Precision:** Scoped `isAdultWarningPage` and `isOnlyForRegisteredUsersPage` to AO3's interstitial markup (`class="caution notice"` / `id="loginform"` without `id="workskin"`) so works or comments quoting those phrases do not false-positive.
- **Session Refresh Cookie Cleanup:** Cleared stale local session cookies (`clearLocalSessionState()`) when `refreshSession()` detects an unauthenticated homepage so `isLoggedIn` stays accurate.
- **Work Download Validation:** Validated AO3 host membership, `Content-Type`, and adult/restricted HTML interstitials in `downloadWork(from:)` so expired-session redirects do not return HTML bytes labeled as binary downloads.
- **Synchronized Logout & Host-Switch Cache Clears:** Serialized background cache/image clears triggered by synchronous `logout()` and `host` switching so immediate subsequent fetches wait for the clear to finish before reading or writing cache entries.
- **Scoped Mock Session Cleanup (`AO3Session.removeMockHandler(for:)`):** Tracked mock sessions weakly in `AO3MockURLProtocol` so deallocated mock sessions are automatically pruned, and added `AO3Session.removeMockHandler(for:)` for explicit immediate unregistration.

### Deprecated
- **`AO3ChapterCommentThread`, `AO3ChapterComment` & `AO3Comment.chapter`:** Deprecated in favor of `AO3CommentThread`, `AO3Comment`, and `AO3Comment.parent` (`AO3CommentParent`).
- **`AO3StatusMonitor.shared`:** Deprecated in favor of `client.status` on an `AO3Client` instance.

## [0.4.0] - 2026-12-09

### Added
- **Dedicated `client.comments` & `client.kudos` API Scopes:** Added `AO3CommentsAPI` (`client.comments`) for all comment reading, unified posting via `AO3CommentAuthor` (`.defaultPseud`, `.pseud(...)`, `.guest(name:email:)`, with `AO3ClientError.requiresGuestSession` when attempting a guest comment while signed in), editing, deleting, moderation, and unreviewed queue operations, and `AO3KudosAPI` (`client.kudos`) for listing and leaving kudos across works and AO3 Admin Posts.
- **Full Polymorphic Comment & Kudos Targets:** Added `AO3Kudoable`, `AO3KudosTarget` (`.work(id:)`, `.adminPost(id:)`), `AO3Kudos`, `AO3NewsRoute.kudos` (`/admin_posts/:id/kudos`), and `AO3ModeratedCommentTarget` (`.work(id:)`, `.adminPost(id:)`). Expanded `AO3CommentTarget` and `AO3Commentable` to cover all AO3 commentable resources—works, chapters, admin posts, comment threads/replies, and tag wrangling comments (`.tag(name:)` / `AO3TagModel`, documented as restricted to Tag Wranglers and Archive Admins on AO3)—and conformed `AO3CommentLink`, `AO3Notification`, `AO3TagModel`, `AO3FicModel`, and `AO3AdminPost`.
- **Unified Bookmark Previews & External-Work Bookmarking (`client.bookmarks`):** Added `previewsPage(for:)`, `allPreviews(for:)`, and `previewsPages(for:)` accepting `AO3BookmarkTarget` or any `AO3Bookmarkable` (`AO3FicModel`, `AO3SeriesModel`, `AO3ExternalWork`) backed by `AO3Parser.parseBookmarkPreviews(html:)`, and moved `createExternalWorkBookmark(externalWork:bookmark:)` onto `AO3BookmarksAPI`.
- **Subscription Targets, Filtering & ID Deletion (`client.account`):** Added `AO3SubscriptionTarget` (`.work(id:)`, `.series(id:)`, `.user(id:)`), `AO3SubscriptionFilter` (`.works`, `.series`, `.users`), `addSubscription(for: AO3SubscriptionTarget)`, `deleteSubscription(id:)`, and optional `filter:` support on `subscriptionsPage`, `allSubscriptions`, `subscriptionsPages`, and `deleteAllSubscriptions`. Fixed user-profile cache invalidation and AO3's `"successfully unsubscribed"` notice matching on subscription mutations.
- **Broader Muting & Blocking (`client.account`):** Broadened `block(_:)` and `mute(_:)` to accept any `AO3AuthorModel` (such as `AO3AuthorLink`, `AO3AuthorPseudLink`, or `AO3PersonSearchResult`), added `block(username:)`, `mute(username:)`, `unblock(id:)`, and `unmute(id:)`, switched `MutedBlockedPOST` from hardcoded `archiveofourown.org` strings to `AO3Endpoint`, and moved cache invalidation to run after confirmation succeeds.
- **Dedicated `client.skins` Scope & Public Invite Queue on `client.site`:** Added `AO3SkinsAPI` (`client.skins`) for public/user skin browsing (`publicPage`, `allPublic`, `publicPages`, `userPage`, `allUser`, `userPages`), `details(for:)`, `preview`, `set`, `unset`, and custom skin CRUD (`create`, `update`, `delete`), and moved public invitation queue methods (`requestInvitation(email:)`, `inviteQueueStatus(for:)`) onto `AO3SiteAPI` (`client.site`).
- **Configurable AO3 Mirror Host (`AO3Host`):** Added `AO3Host` (`main`, `usableHosts`, `canBeUsedAsHost`), `AO3Client.host` (`@Observable`), `AO3Client.setHost(_:)` (throwing `AO3ClientError.unsupportedHost(_:)` for redirect/legacy hosts like `.short` and `.insecure`), and `host:` parameters on `AO3Client.init`, `AO3Endpoint.url(page:host:bypassAdultBlock:)`, and response model URL helpers (`AO3ChapterLink.url(host:)`, `AO3AuthorLink.url(host:)`/`profileURL(host:)`/`profileImageURL(host:)`, `AO3Collection.url(host:)`, `AO3Image.defaultLight(host:)`), routing all GET, POST (`Referer`/`Origin`), cookie, and AO3-hosted image requests through the active host.
- **Batch Work, Series & Pseud-Scoped Orphaning:** Added `client.works.orphan(ids:useDefaultPseud:pseudID:)`, `client.series.orphan(id:useDefaultPseud:pseudID:)` (plus `AO3SeriesModel` overload), and optional `pseudID:` scoping across all `orphan` overloads.

### Changed
- **Safer `AO3Client` Defaults:** Changed `bypassAdultBlock` to default to `false` and `restrictImagesToAO3Hosts` to default to `true` across both `AO3Client` initializers, and updated `README.md`, `PRIVACY.md`, and DocC documentation accordingly.
- **Removed Unused Error Case:** Removed unused `AO3ClientError.notImplemented`.
- **Version Bump:** Updated `AO3Client.version` to `0.4.0`.

### Fixed
- **Authenticated Comment Replies Form Endpoint:** Fixed `AO3CommentTarget.comment(id:).commentHostEndpoint` to target `/comments/:id/comments/new` instead of `/comments/:id` (`comments/show.html.erb` does not render `_comment_form`), preventing `AO3ClientError.pseudNotFound` when posting authenticated replies.
- **Relative Bookmark Form Actions:** Updated `BookmarksPOST` to resolve relative form `action` paths against the form `referer` URL instead of a hardcoded `https://archiveofourown.org` host.
- **Work Orphaning Form Parameter:** Fixed `orphanWork` to submit `work_ids[]` instead of singular `work_id`, matching AO3's `OrphansController#load_orphans` (`params[:work_ids]`), and added detection for AO3's orphan permission/missing-target flash error messages.

### Deprecated
- **Work-Scoped Comment, Kudos & External-Work Bookmark Methods:** Deprecated comment, kudos, and `createExternalWorkBookmark` methods on `AO3WorksAPI` (forwarding to `client.comments`, `client.kudos`, and `client.bookmarks`), as well as `AO3WorkKudos` / `AO3Kudos.workID` / `AO3Parser.parseWorkKudos` in favor of `AO3Kudos` and `AO3Parser.parseKudos(html:target:)`.
- **Work-Only Bookmark Previews & Mismatched Bookmark Sources:** Deprecated `workPreviewsPage`, `allWorkPreviews`, `workPreviewsPages` on `AO3BookmarksAPI`, `AO3Parser.parseWorkBookmarks(html:)`, and `AO3BookmarkSource.series` / `.externalWork` (which return short `AO3BookmarkPreview` blurbs rather than full `AO3FicBookmark` blurbs) in favor of `client.bookmarks.previewsPage(for:)` / `allPreviews(for:)` / `previewsPages(for:)`.
- **Account-Scoped Skin & Public Invite Queue Methods:** Deprecated all skin methods (`publicSkinsPage`, `allPublicSkins`, `publicSkinsPages`, `userSkinsPage`, `allUserSkins`, `userSkinsPages`, `setSkin`, `unsetSkin`, `skinDetails`, `previewSkin`, `createSkin`, `updateSkin`, `deleteSkin`) and public invite queue methods (`requestInvitation`, `inviteQueueStatus`) on `AO3AccountAPI` in favor of `client.skins` and `client.site`.

## [0.3.2] - 2026-12-09

### Added
- **Privacy Manifest & Disclosure:** Bundled `Sources/AO3Kit/PrivacyInfo.xcprivacy` (Apple Privacy Manifest) in `Package.swift` and added `PRIVACY.md` documenting contacted domains, cookie/cache storage, and zero telemetry.
- **Repository & Documentation Metadata:** Added `.spi.yml` for hosted DocC documentation on Swift Package Index, `SECURITY.md` for private vulnerability reporting, and GitHub issue templates (`.github/ISSUE_TEMPLATE/`).

### Changed
- **Version Bump:** Updated `AO3Client.version` to `0.3.2`.

### Fixed
- **Profile, Pseuds & Preferences POST Actions:** Fixed `updateProfile` to submit `profile[title]` / `profile[about_me]` (matching `ProfileController#profile_params`), removed unpermitted `pseud[icon_alt_text]` / `pseud[icon_comment_text]` fields from `createPseud` / `updatePseud`, fixed `AO3UserPreferences.toFormItems()` to send `preference[minimize_search_engines]`, and stopped unconditionally emitting legacy unpermitted preference keys unless present in the parsed form.
- **Comments & Single-Pseud Accounts:** Added a hidden `<input name="comment[pseud_id]">` fallback to `AO3Parser.parsePseudIDs` so single-pseud users can post comments, and removed unpermitted `comment[commentable_type]` / `comment[commentable_id]` fields from `CommentPOST`.
- **Works Draft ID Extraction:** Updated `AO3Parser.parseWorkIDFromResponse` to iterate all matching `<form action="/works/...">` elements so the navbar `/works/search` form doesn't shadow the created work ID on draft preview pages.
- **External Works, Skins, History & Invitations:** Removed unpermitted `external_work[freeform_string]` from `createExternalWorkBookmark`, fixed `createSkin` to send top-level `skin_type` and only include `skin[public]` when `isPublic` is `true`, fixed `clearHistory()` to POST to `.clearHistoryAction` (`/readings/clear`), and updated `inviteFriend(email:)` to extract and submit an unsent `invitation[id]` via `AO3Parser.parseFirstUnsentInvitationID`.
- **Test Suite Stability:** Eliminated a task-scheduling race in `ConcurrencyTests.lastWaiterCancellationCancelsUnderlyingTask` by sharing the underlying operation closure across callers and awaiting cancellation propagation cleanly.

## [0.3.1] - 2026-12-08

### Added
- **`AO3Session` Presets & Mocking:** Added `AO3Session.default`, `makeDefault(...)`, `makeEphemeral(...)`, and `makeMock(...)` (`URLProtocol`-based isolated mock sessions) for clean cookie isolation, custom timeouts, and deterministic testing without live network calls.
- **`AO3KitTests` Test Target:** Added a Swift Testing suite (33 tests across URL dissection, cache key safety & schema versioning, task deduplication & rate limiting, and mock-session client integration) wired into macOS and Linux CI.
- **Observable `bypassAdultBlock`:** Made `AO3Client.bypassAdultBlock` a `Mutex`-backed `@Observable` property with automatic stale `view_adult` cookie cleanup when set to `false`, plus explicit `setAdultBlockBypassCookie(enabled:)` for apps syncing with `WKWebView`.

### Changed
- **Removed `AO3NetworkMonitor` Pre-Flight Gating:** Dropped `NWPathMonitor` pre-flight blocking so `URLSession` handles Wi-Fi/cellular handoffs and offline errors natively across Apple platforms, Linux, and offline mock tests.
- **Version Bump:** Updated `AO3Client.version` to `0.3.1`.

### Fixed
- **Concurrency & Rate Limiting:** Keyed `AO3TaskTracker` in-flight entries by `(key, result type)` so concurrent calls sharing a key with different return types cannot overwrite each other or strand continuations; added `maxWait` to `AO3RateLimiter.waitIfNeeded(maxWait:)` so queued requests fail fast with `.rateLimited(retryAfter:)` during long server-imposed penalties.
- **Status Monitor & Auth:** Added a 60 s failure cooldown and shorter 120 s outage cache TTL to `AO3StatusMonitor`, deferred uptime showcase HTML fetching until `uptimeDays` is empty, matched AO3's actual bad-credential messages (`"doesn't match our records"` / `"does not match our records"`) case-insensitively in `AuthPOST.login`, and ignored reserved `/users/` path segments during username extraction.
- **Works, Chapters & Series Parsers:** Excluded `.end` from work header notes so endnotes-only works don't duplicate into `notes`; fixed chapter endnotes (`div.end.notes` / `chapter_N_endnotes`) and chapter-specific co-author bylines (`h4.heading.byline`); stripped AO3's hidden `h3.landmark.heading` (`"Chapter Text"` / `"Work Text:"`) from chapter HTML; fixed blurb `isRestricted` (`img[title=Restricted]`), comma-formatted chapter counts, `/works/` links inside collection paths, case-insensitive content rating matching, and multi-creator series (`Creators:`).
- **Account, Collections, Tags & Site Parsers:** Verified and fixed against `otwarchive` templates: external work title/URL/author extraction, profile edit draft field names (`profile[title]`, `profile[about_me]`), singular `"1 work"` pseud count, bookmark collections (`ul.meta.commas:not(.tags)`), related works translation tables (`#translationsofme`, `#translationsbyme`), co-creator requests table (`fieldset.creatorships`), collection profile `#faq`/`#rules`, user collection items (`ul.index.group > li.collection.item`), challenge signups/assignments/claims, `minimize_search_engines` preference key, skin title/metadata/parent skins (`div.parents.module`), tag `Category` case-insensitivity and nested `childCategories`, language display names (`span[lang]`), FAQ category slug/anchor filtering and TOC heading exclusion, and known issues `h4.heading` date extraction.

## [0.3.0] - 2026-12-06

### Added
- **Typed HTTP Errors:** Added `.httpStatus(Int)`, `.notFound`, `.forbidden`, and `.rateLimited(retryAfter:)` to `AO3ClientError` (conforming to `Equatable` and `Sendable`), replacing `URLError` status-code smuggling.
- **`AO3KudosResult` & Created IDs:** `leaveKudos` now returns `AO3KudosResult` (`.left` / `.alreadyLeft` on HTTP `422`); `bookmarks.create`, `postComment`, and `postGuestComment` now return `@discardableResult Int?` with the newly created ID when present.
- **`AO3PageLimit`:** Migrated all `all...` pagination methods from `maxPages: Int? = nil` to `AO3PageLimit` (`.pages(10)` default, `.unlimited`, and `ExpressibleByIntegerLiteral`).
- **Series & External-Work Bookmarks:** Added `AO3BookmarkedItem`, `AO3BookmarkVisibility` + `isRec`, and `public init` to `AO3FicBookmark` and `AO3BookmarkPreview`, with deprecated `ficPreview` and `status` compatibility accessors.
- **Result Provenance (`AO3Loaded<Value>`):** Wrapped cached read APIs in `AO3Loaded<Value>` with `AO3DataSource` (`.network` / `.cache(cachedAt:isStale:)`), backed by `cachedAt` tracking in `AO3Cache`.
- **Typed Pseud Comment Overloads:** Added `AO3AuthorPseudLink` overloads and optional `pseudName: String? = nil` default to `postComment`.
- **Raise-Only Limiter Delay:** Added `AO3RateLimiter.raiseMinimumDelay(to:)` and a 300 s default cap on `imposePenalty(seconds:)`.
- **Android CI:** Added Android build verification workflow (`.github/workflows/ci-android.yml`).
- **DocC Coverage & Toolchain Floor:** Added Quick Help / DocC documentation across all 13 public API scopes and lowered `swift-tools-version` from `6.4` to `6.2`.
- **Lazy `AsyncSequence` Pagination (`AO3PageSequence`):** Added `AO3PageSequence` and lazy `...Pages(...)` streaming methods across all paginated `EntryPoints/` scopes.
- **Response Model Initializers & Cache Schema Versioning:** Added `public init` to all remaining response structs, made stored `id` properties immutable (`let`), and added `AO3Cache.schemaVersion` to disk envelopes so outdated cached schemas evict cleanly.
- **Configurable Rate-Limit Fast-Fail & Image Host Allowlist:** Added `maxAutomaticRetryAfter` (default `30` s) to fail fast instead of sleeping through long `Retry-After` penalties, and optional `restrictImagesToAO3Hosts` (default `false`) on `AO3Client.init`.

### Changed
- **Unified Parameter Labels:** Standardized argument labels across `EntryPoints/` (`for:`, `in:`, `to:`, `id:`/`_`, and `on:`-first `postComment`/`postGuestComment`).

### Fixed
- **Cache Key Safety:** Made `ao3CacheKeySafe` injective (`~` -> `~7E`, space -> `~20`) and added case-insensitive-FS-safe `ao3DiskFileName` in `AO3Cache` and `AO3ImageStore` to prevent APFS collisions.
- **Archive Warning & Rating Parsing:** Matched `"Underage Sex"`, `"Underage"`, and `"Choose Not To Use Archive Warnings"` case-insensitively with error logging for unrecognized warnings and ratings; fixed `parseSeriesLinks` `partIndex` extraction, protocol-relative URLs in `parseImage`, absolute URLs in `parseAuthorLink`, multi-block work skin CSS extraction, `<br>` / list-item preservation in `extractText`, and ordered chapter extraction.
- **Parser Health & Performance:** Added `parseElements` empty-result/missing-`#main` guards and partial-drop logging, sliced `<ol class="pagination">` before DOM parsing, and converted `AO3Parser` to an `enum`.
- **Rate Limiter Reliability:** Switched `AO3RateLimiter` to `ContinuousClock` with a claim-on-ready loop, eliminating slot leaks on task cancellation and waiter bursts after penalties.
- **Networking & Outage Handling:** Made `AO3OperationalStatus.unknown` fail open, added a 12 s timeout to `AO3StatusMonitor`, added RFC 7231 HTTP-date `Retry-After` and `503` backoff, routed `downloadWork` through `executeNetworkCall` with filename sanitization, derived XHR `Origin` dynamically, narrowed POST CSRF body retries, added last-waiter cancellation to `AO3TaskTracker`, and fixed an early-cancellation race in `URLSession+Linux`.
- **Cache & Session Isolation:** Preserved filter query items in paginated cache keys, gated stale-cache fallback on transient errors (always rethrowing cancellation), cleared cache on login/logout, fixed `isLoggedIn` guest `_otwarchive_session` false-positives, wired `@Observable` tracking for `cachedUsername`, added atomic + file-protected disk writes on `AO3Cache`/`AO3ImageStore`, validated image URL schemes, and rate-limited AO3-hosted image fetches.
- **Destructive Safety:** Removed the default `useDefaultPseud = true` argument from `WorksAPI.orphan`.

## [0.2.0] - 2026-12-04

### Added
- **Linux Support:** Full Swift 6 Linux compatibility across the entire package, including a `FoundationNetworking` async/await `URLSession` shim (`URLSession+Linux`), cross-platform `OSLog` fallback in `Logger`, `#if canImport(Network)` guarding for `NWPathMonitor`, `FoundationXML` imports for Atom feed parsing, `autoreleasepool` guarding, and Linux fallbacks for `LocalizedStringResource` and `String(localized:)` (`LinuxCompatibility`).
- **Typed Cache Identity & Cascading Invalidation:** Introduced `AO3CacheID`, `AO3Cachable`, `AO3EndpointRoute`, and `AO3CacheRelation` (`.immediate`, `.secondary`, `.indirect`) with deterministic, readable, filesystem-safe `cacheKey` generation across `AO3Endpoint` and all route enums, plus parent-scoped `relatedEndpoints` mapping.
- **`AO3Cache` Endpoint-Aware API:** Added `set`, `get`, `invalidate`, and `delete` methods accepting `AO3CacheID` or `AO3Endpoint` alongside an optional `manualKey` for custom or sub-keyed entries (such as pagination), with depth-based cascading invalidation (`minimumRelation`).

### Changed
- **Removed `CryptoKit` Dependency:** Replaced `SHA256` filename hashing in `AO3Cache` and `AO3ImageStore` with pure-Swift readable filename sanitization and a 64-bit FNV-1a length cap for long keys.
- **Migrated Internal Cache Call Sites:** Updated `AO3Client`, `AO3StatusMonitor`, and all GET, POST, and EntryPoint helpers to use `AO3CacheID` / `AO3Endpoint` caching and typed cascading invalidations.
- **Cross-Platform Retry & Error Handling:** Updated `AO3Client` HTTP status error handling (`422` CSRF retries and `429`/`5xx` GET retries) to work consistently on both Apple platforms and Linux, and replaced C `pow`/`String(format:)` calls with pure Swift.
- **Tooling:** Added `/.build-linux` to `.gitignore` and bumped `AO3Client.version` to `0.2.0`.

### Deprecated
- **Legacy `String`-Keyed `AO3Cache` Methods:** Deprecated `set(_:forKey:ttl:)`, `get(forKey:as:)`, `delete(forKey:)`, `invalidate(containing:)`, `invalidate(withPrefix:)`, `delete(containing:)`, and `delete(withPrefix:)` in favor of the new `AO3CacheID` / `AO3Endpoint` methods (simplified internally to forward through `manualKey`).

## [0.1.1] - 2026-12-02

### Changed
- **Parser Improvements:** General parser reliability improvements, `AO3RateLimiter` task cancellation checks, and `GET` pagination guards.
- **Platform Targets:** Updated `visionOS` minimum deployment target to `2.0`.

## [0.1.0] - 2026-11-25

### Added
- **Core Networking & Infrastructure:** `AO3Client` with Swift 6 (`ApproachableConcurrency`) support, `AO3Version` (`0.1.0`), automatic CSRF token handling, `429` rate-limit backoff, request deduplication, `AO3Cache`, `AO3ImageStore`, `AO3StatusMonitor` (`client.status`), and complete `AO3Endpoint` URL building and `AO3Client.dissect(url:)` parsing.
- **Reader & Discovery:** Works, chapters, full-work downloads (EPUB/AZW3/MOBI/PDF/HTML), kudos lists, bookmarks, series, user/pseud profiles, collections, media/fandom directories, languages, tag details, Tag Atom feeds (`client.tags.feed`), filtered/sorted list sources, search exclusions, and all 21 autocomplete scopes.
- **Community & Moderation:** Authenticated and guest comments, comment edit/delete/moderation, unreviewed comments listing, kudos, inbox management, subscriptions, muted/blocked users, gift accept/refuse, collection people/requests, and collection join/leave.
- **Authoring CRUD:** Full Works CRUD (create, edit, edit tags, post draft, delete, import, orphan, remove co-creatorship), Chapters CRUD (add, edit, post draft, delete, reorder), Series CRUD & work reordering, collection items & invite approvals, and External Works fetch & creation.
- **Account, Skins & Challenges:** User preferences, favorite tags, site/work skins (list, details/CSS, preview, set/unset, CRUD), profile & pseuds CRUD, challenge dashboard (signups, assignments, claims, tag sets, nominations), credentials & password reset, and invite queue status/invitations.
- **Site Info & Support (`client.site`):** FAQ categories and pages, known issues, static pages, abuse reports, and support request submission.
- **Protocols:** `AO3Response`, `AO3FicModel`, `AO3SeriesModel`, `AO3AuthorModel`, `AO3CollectionModel`, `AO3TagModel`, `AO3SkinModel`, `AO3Bookmarkable`, `AO3Commentable`, `AO3Subscribable`, `AO3Blockable`/`AO3Mutable`, and `AO3IconPresentable`.
