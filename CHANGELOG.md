# Changelog

All notable changes to `AO3Kit` will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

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

## [0.1.0] - 2026-11-25

### Added
- **Core Networking & Infrastructure:** `AO3Client` with Swift 6 (`ApproachableConcurrency`) support, `AO3Version` (`0.1.0`), automatic CSRF token handling, `429` rate-limit backoff, request deduplication, `AO3Cache`, `AO3ImageStore`, `AO3StatusMonitor` (`client.status`), and complete `AO3Endpoint` URL building and `AO3Client.dissect(url:)` parsing.
- **Reader & Discovery:** Works, chapters, full-work downloads (EPUB/AZW3/MOBI/PDF/HTML), kudos lists, bookmarks, series, user/pseud profiles, collections, media/fandom directories, languages, tag details, Tag Atom feeds (`client.tags.feed`), filtered/sorted list sources, search exclusions, and all 21 autocomplete scopes.
- **Community & Moderation:** Authenticated and guest comments, comment edit/delete/moderation, unreviewed comments listing, kudos, inbox management, subscriptions, muted/blocked users, gift accept/refuse, collection people/requests, and collection join/leave.
- **Authoring CRUD:** Full Works CRUD (create, edit, edit tags, post draft, delete, import, orphan, remove co-creatorship), Chapters CRUD (add, edit, post draft, delete, reorder), Series CRUD & work reordering, collection items & invite approvals, and External Works fetch & creation.
- **Account, Skins & Challenges:** User preferences, favorite tags, site/work skins (list, details/CSS, preview, set/unset, CRUD), profile & pseuds CRUD, challenge dashboard (signups, assignments, claims, tag sets, nominations), credentials & password reset, and invite queue status/invitations.
- **Site Info & Support (`client.site`):** FAQ categories and pages, known issues, static pages, abuse reports, and support request submission.
- **Protocols:** `AO3Response`, `AO3FicModel`, `AO3SeriesModel`, `AO3AuthorModel`, `AO3CollectionModel`, `AO3TagModel`, `AO3SkinModel`, `AO3Bookmarkable`, `AO3Commentable`, `AO3Subscribable`, `AO3Blockable`/`AO3Mutable`, and `AO3IconPresentable`.
