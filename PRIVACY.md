# Privacy & Network Disclosure

`AO3Kit` is an unofficial, open-source client library for Archive of Our Own (AO3). It contains **no analytics, no telemetry, no advertising SDKs, and no third-party tracking**. Its sole dependency (`SwiftSoup`) operates entirely offline to parse HTML.

This document summarizes every external network destination and local storage mechanism used by `AO3Kit` to help app developers complete App Store Privacy Nutrition Labels, Xcode Privacy Reports, and Google Play Data Safety disclosures.

## Network Destinations

| Destination | Purpose | Configurable / Optional? |
| --- | --- | --- |
| `archiveofourown.org` (or selected `AO3Host` mirror) | Primary AO3 web pages, search, downloads, authenticated actions, and AO3-hosted avatars/icons. | Core functionality. Defaults to `archiveofourown.org` (`AO3Host.main`); apps may switch to another official HTTPS mirror (`archiveofourown.com`, `archiveofourown.net`, `archiveofourown.gay`, `archive.transformativeworks.org`) via `AO3Client.init(host:)`, `client.host`, or `try client.setHost(_:)`. |
| `otwstatus.org` | Operational status, uptime history, and incident checks via `client.status` and automatic outage culling. | Disable automatic checks by passing `cullRequestsOnOutage: false` to `AO3Client.init`. |
| Third-party image hosts | Embedded artwork or external icons referenced inside AO3 works or profiles when fetched through `client.images`. | Blocked by default (`restrictImagesToAO3Hosts: true`); pass `restrictImagesToAO3Hosts: false` to `AO3Client.init` to allow non-AO3 image hosts. |

> **Note:** `AO3Client.dissect(url:)` and `AO3Client.isAO3(url:)` also recognize redirect-only (`ao3.org`) and legacy (`insecure.archiveofourown.org`) AO3 domains locally without making network requests. `AO3Client` rejects those non-usable domains as active request hosts (`AO3Host.canBeUsedAsHost == false`).

## Local Storage & Cookies

* **Session Cookies (`HTTPCookieStorage`):** By default, `AO3Session.default` uses `HTTPCookieStorage.shared` so logged-in AO3 sessions persist across app launches (scoped to the active `AO3Host`). Apps requiring isolated or non-persistent sessions can pass `AO3Session.makeEphemeral()` (or a custom `cookieStorage` via `AO3Session.makeDefault(...)`). Switching `client.host` clears cached CSRF tokens and `cachedUsername`; calling `client.account.logout()` or `client.account.logoutFromServer()` clears AO3 session cookies across all `AO3Host.usableHosts`, along with cached CSRF tokens and cached pages.
* **Adult Content Bypass (`bypassAdultBlock`):** Defaults to `false` and automatically removes any existing `view_adult` cookie across all `AO3Host.usableHosts` in the client's `cookieStorage`. Setting `bypassAdultBlock = true` appends `?view_adult=true` per request without writing a cookie; `setAdultBlockBypassCookie(enabled: true)` writes the cookie for the active `AO3Host` only.
* **Response Cache (`AO3Cache`):** Defaults to `.memoryOnly` (nothing written to disk). If configured with `.diskOnly` or `.both`, cached responses are written atomically with file protection (`completeFileProtectionUntilFirstUserAuthentication` on Apple platforms).
* **Image Cache (`AO3ImageStore`):** Defaults to `.both` (memory + disk cache up to 100 MB) with atomic, file-protected writes. Pass `storageStrategy: .memoryOnly` to disable disk caching.

## Apple Privacy Manifest

`AO3Kit` bundles `Sources/AO3Kit/PrivacyInfo.xcprivacy` (automatically aggregated by Xcode's Privacy Report):

* `NSPrivacyTracking`: `false`
* `NSPrivacyTrackingDomains`: empty
* `NSPrivacyCollectedDataTypes`: empty (AO3Kit does not collect or transmit data to its maintainers; apps that store or process AO3 user credentials or reading data should declare their own app-level data handling accordingly)
* `NSPrivacyAccessedAPITypes`: empty (AO3Kit does not call Apple Required Reason APIs)

## Unreleased Changes (Upcoming)

The following privacy and storage hardening improvements are on `main` and scheduled for the next release:

* **Per-Client Status Monitoring (`client.status`):** `AO3StatusMonitor` is now scoped per `AO3Client` instance using the client's `URLSession` and `User-Agent`, and uses `.memoryOnly` caching (nothing written to disk).
* **Disk Cache Sensitivity & Policy (`AO3DiskCachePolicy` / `AO3CacheSensitivity`):** `AO3CacheStrategy.diskOnly` and `.both` now default to `AO3DiskCachePolicy.publicOnly`, keeping `.sensitive` account endpoints (inbox, reading history, preferences, subscriptions, muted/blocked lists, drafts, forms, current-user metadata), any `.user` route matching `client.cachedUsername`, and unclassified URLs during a logged-in session strictly in memory (never written to disk or `AO3Cache_Index.json`, and removing any prior public disk copy if elevated to `.sensitive`). Pass `.diskOnly(.all)` or `.both(.all)` to opt into persisting sensitive entries to disk. Note that `.public` means publicly accessible on AO3—not private to the reader: cached public works, tags, and search keys still reflect reading interests on disk unless `.memoryOnly` or encryption with `obfuscateFileNames: true` is used.
* **Filesystem Hardening (`AO3FileProtection`):** `AO3Cache` and `AO3ImageStore` now enforce owner-only POSIX permissions (`0700` on cache directories, `0600` on written files), explicitly exclude cache directories from backups (`isExcludedFromBackup = true`) on Apple platforms, and support configurable Apple file protection via `fileProtection:` (`.completeUntilFirstUserAuthentication` default or `.complete`).
* **Optional Disk Cache Encryption (`AO3CacheEncryptionConfig`):** `AO3Cache` and `AO3ImageStore` now accept an `encryption:` configuration (default `.none`) supporting custom payload encryption, optional one-way filename obfuscation closures, and an optional `version: String?` tag (which also works as a general cache-busting tag even without payload encryption), as well as built-in Apple `CryptoKit` presets (HKDF-SHA256-separated AES-GCM + HMAC-SHA256 with a caller-supplied `SymmetricKey` or local `ThisDeviceOnly` Keychain-backed key, defaulting to `"cryptoKit-v1"`). When enabled, cached payloads and `AO3Cache_Index.json` are encrypted at rest; unreadable, mode-mismatched, or version-mismatched `AO3Cache` entries are evicted cleanly on read and during `purgeExpired()` (which also removes expired entries otherwise retained under `.keepUntilReplaced`), and `AO3ImageStore` sweeps obsolete on-disk image files on startup when its encryption mode or `version` changes.
* **Selective Sensitive Wipe & Session/Host Cleanup:** Added `AO3Cache.clearSensitive()` to purge `.sensitive` entries from memory and disk while keeping `.public` entries intact. `AO3Client` now also clears `imageStore` on login/logout, clears `cache` when switching the active `AO3Host`, and synchronizes those clears ahead of immediate subsequent reads.
* **Image Request Cookie Isolation & Redirect Enforcement:** `client.images` requests now disable cookie handling (`httpShouldHandleCookies = false`), enforce `restrictImagesToAO3Hosts` across HTTP redirects and final response URLs, and cap single-image payloads via `maxImageBytes` (default `25 MB`).
