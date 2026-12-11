//
//  AccountAPI.swift
//  AO3Kit
//
//  Created by İsmail Ata Bayraktutan on 10.11.2026.
//

/// API scope for authenticated user session management, inbox, reading history, subscriptions, skins, preferences, authoring dashboard, and account settings.
public struct AO3AccountAPI: Sendable {
    internal let client: AO3Client
    
    // MARK: Session State & Auth
    
    /// Whether an authenticated session is currently active (based on `cachedUsername` or the `user_credentials` cookie).
    public var isLoggedIn: Bool { client.isLoggedIn }
    /// The username of the currently authenticated user, if known.
    public var cachedUsername: String? { client.cachedUsername }
    
    /// Authenticates with AO3 (`POST /users/login`), clears prior cached pages, and updates `cachedUsername`.
    @discardableResult
    public func login(username: String, password: String, rememberMe: Bool = true) async throws -> Bool {
        try await client.login(username: username, password: password, rememberMe: rememberMe)
    }
    
    /// Clears local AO3 authentication cookies, cached tokens, and cached pages without making a network request.
    /// Use `logoutFromServer()` to also invalidate the session on AO3 (`DELETE /users/logout`).
    public func logout() {
        client.logout()
    }
    
    /// Logs out on the AO3 server (`DELETE /users/logout`) and clears local session cookies, cached tokens, and cached pages.
    public func logoutFromServer() async throws {
        try await client.logoutFromServer()
    }
    
    /// Verifies the active session cookies against AO3 (`GET /`), priming `cachedUsername` and `cachedCSRFToken`.
    ///
    /// Use this after adopting cookies from an external login (such as `WKWebView`) or after relaunching a session
    /// created with `rememberMe: false`. Returns the authenticated username, or `nil` if not signed in.
    @discardableResult
    public func refreshSession() async throws -> String? {
        try await client.refreshSession()
    }
    
    /// Fetches basic identity info (username, default pseud, avatar) for the currently authenticated user.
    public func userLink(fallbackStrategy: AO3CacheFallbackStrategy = .useCache) async throws -> AO3Loaded<AO3AuthorLink> {
        try await client.fetchCurrentUser(fallbackStrategy: fallbackStrategy)
    }
    
    /// Fetches the full public profile metadata for the currently authenticated user.
    public func profile(fallbackStrategy: AO3CacheFallbackStrategy = .useCache) async throws -> AO3Loaded<AO3AuthorMetadata> {
        try await client.fetchCurrentUserProfile(fallbackStrategy: fallbackStrategy)
    }
    
    /// Fetches author statistics (`/users/:username/stats`) for the currently authenticated user.
    public func statistics(fallbackStrategy: AO3CacheFallbackStrategy = .useCache) async throws -> AO3Loaded<AO3UserStatistics> {
        let username = try await client.resolveCurrentUsername()
        
        return try await client.fetchCachedItem(
            endpoint: .user(username: username, route: .stats),
            fallbackStrategy: fallbackStrategy
        ) { html in
            try AO3Parser.parseUserStatistics(html: html, username: username)
        }
        
    }
    
    // MARK: Inbox
    
    /// Fetches a single page of inbox notifications (`/users/:username/inbox`).
    public func inboxPage(
        page: Int = 1,
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) async throws -> AO3Loaded<AO3PaginatedResult<AO3Notification>> {
        let username = try await client.resolveCurrentUsername()
        
        return try await client.fetchPaginated(
            endpoint: .user(username: username, route: .inbox),
            page: page,
            fallbackStrategy: fallbackStrategy,
            parser: AO3Parser.parseInbox
        )
        
    }
    
    /// Fetches inbox notifications across pages up to `maxPages`.
    public func allInbox(
        maxPages: AO3PageLimit = .pages(10),
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache,
        progressHandler: (@Sendable (_ currentPage: Int, _ totalPages: Int) -> Void)? = nil
    ) async throws -> AO3Loaded<[AO3Notification]> {
        let username = try await client.resolveCurrentUsername()
        
        return try await client.fetchAllItems(
            endpoint: .user(username: username, route: .inbox),
            maxPages: maxPages,
            progressHandler: progressHandler,
            fallbackStrategy: fallbackStrategy,
            parser: AO3Parser.parseInbox
        )
        
    }
    
    /// Applies a bulk inbox action (mark read, mark unread, or delete) to the specified comment IDs.
    public func manageInbox(commentIDs: [Int], action: AO3InboxAction) async throws {
        try await client.manageInbox(commentIDs: commentIDs, action: action)
    }
    
    // MARK: Reading History & Marked for Later
    
    /// Fetches a single page of the user's reading history or Marked for Later list.
    public func historyPage(
        showMarkedForLater: Bool = false,
        page: Int = 1,
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) async throws -> AO3Loaded<AO3PaginatedResult<AO3HistoryFicPreview>> {
        let username = try await client.resolveCurrentUsername()
        return try await client.fetchUserHistoryPage(
            for: username,
            showMarkedForLater: showMarkedForLater,
            page: page,
            fallbackStrategy: fallbackStrategy
        )
    }
    
    /// Fetches the user's reading history or Marked for Later list across pages up to `maxPages`.
    public func allHistory(
        showMarkedForLater: Bool = false,
        maxPages: AO3PageLimit = .pages(10),
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache,
        progressHandler: (@Sendable (_ currentPage: Int, _ totalPages: Int) -> Void)? = nil
    ) async throws -> AO3Loaded<[AO3HistoryFicPreview]> {
        let username = try await client.resolveCurrentUsername()
        return try await client.fetchAllUserHistory(
            for: username,
            showMarkedForLater: showMarkedForLater,
            maxPages: maxPages,
            fallbackStrategy: fallbackStrategy,
            progressHandler: progressHandler
        )
    }
    
    /// Deletes a single reading history entry by its reading ID.
    public func deleteFromHistory(id readingID: Int) async throws {
        try await client.deleteFromHistory(readingID: readingID)
    }
    
    /// Permanently clears the authenticated user's entire reading history.
    public func clearHistory() async throws {
        try await client.clearHistory()
    }
    
    // MARK: Subscriptions
    
    /// Fetches a single page of the user's active subscriptions (`/users/:username/subscriptions`), optionally filtered by type.
    public func subscriptionsPage(
        filter: AO3SubscriptionFilter? = nil,
        page: Int = 1,
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) async throws -> AO3Loaded<AO3PaginatedResult<AO3Subscription>> {
        let username = try await client.resolveCurrentUsername()
        return try await client.fetchSubscriptionsPage(for: username, filter: filter, page: page, fallbackStrategy: fallbackStrategy)
    }
    
    /// Fetches the user's active subscriptions across pages up to `maxPages`, optionally filtered by type.
    public func allSubscriptions(
        filter: AO3SubscriptionFilter? = nil,
        maxPages: AO3PageLimit = .pages(10),
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache,
        progressHandler: (@Sendable (_ currentPage: Int, _ totalPages: Int) -> Void)? = nil
    ) async throws -> AO3Loaded<[AO3Subscription]> {
        let username = try await client.resolveCurrentUsername()
        return try await client.fetchAllSubscriptions(
            for: username,
            filter: filter,
            maxPages: maxPages,
            fallbackStrategy: fallbackStrategy,
            progressHandler: progressHandler
        )
    }
    
    /// Subscribes to or unsubscribes from any `AO3Subscribable` target (work, series, or user) based on its current state.
    public func toggleSubscription<Target: AO3Subscribable>(for target: Target) async throws {
        try await client.toggleSubscription(for: target)
    }
    
    /// Subscribes to a work, series, or user by `AO3SubscriptionTarget` without requiring full metadata first.
    public func addSubscription(for target: AO3SubscriptionTarget) async throws {
        try await client.addSubscription(for: target)
    }
    
    /// Subscribes to any `AO3Subscribable` target (work, series, or user).
    public func addSubscription<Target: AO3Subscribable>(for target: Target) async throws {
        try await client.addSubscription(for: target)
    }
    
    /// Unsubscribes from an `AO3Subscribable` target.
    public func deleteSubscription<Target: AO3Subscribable>(for target: Target) async throws {
        try await client.deleteSubscription(for: target)
    }
    
    /// Deletes a subscription by its numeric subscription record ID.
    public func deleteSubscription(id subscriptionID: Int) async throws {
        try await client.deleteSubscription(id: subscriptionID)
    }
    
    /// Deletes a specific `AO3Subscription` record.
    public func deleteSubscription(for subscription: AO3Subscription) async throws {
        try await client.deleteSubscription(for: subscription)
    }

    /// Permanently deletes all subscriptions for the authenticated user, optionally restricted to a specific `AO3SubscriptionFilter`.
    public func deleteAllSubscriptions(filter: AO3SubscriptionFilter? = nil) async throws {
        try await client.deleteAllSubscriptions(filter: filter)
    }
    
    // MARK: Muted & Blocked Users
    
    /// Fetches a single page of the user's muted or blocked accounts list.
    public func moderationListPage(
        _ type: AO3ModerationListType,
        page: Int = 1,
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) async throws -> AO3Loaded<AO3PaginatedResult<AO3MutedBlockedLink>> {
        let username = try await client.resolveCurrentUsername()
        return try await client.fetchPaginated(
            endpoint: type.endpoint(for: username),
            page: page,
            fallbackStrategy: fallbackStrategy,
            parser: AO3Parser.parseMutedOrBlockedUsers
        )
    }
    
    /// Fetches the user's muted or blocked accounts list across pages up to `maxPages`.
    public func allModerationList(
        _ type: AO3ModerationListType,
        maxPages: AO3PageLimit = .pages(10),
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache,
        progressHandler: (@Sendable (_ currentPage: Int, _ totalPages: Int) -> Void)? = nil
    ) async throws -> AO3Loaded<[AO3MutedBlockedLink]> {
        let username = try await client.resolveCurrentUsername()
        return try await client.fetchAllItems(
            endpoint: type.endpoint(for: username),
            maxPages: maxPages,
            progressHandler: progressHandler,
            fallbackStrategy: fallbackStrategy,
            parser: AO3Parser.parseMutedOrBlockedUsers
        )
    }
    
    /// Blocks a user by username.
    public func block(username: String) async throws {
        try await client.blockUser(username: username)
    }

    /// Blocks any `AO3AuthorModel` user (e.g., `AO3AuthorLink`, `AO3AuthorPseudLink`, `AO3AuthorMetadata`, `AO3PersonSearchResult`).
    public func block<User: AO3AuthorModel>(_ target: User) async throws {
        try await client.blockUser(username: target.username)
    }

    /// Unblocks a user by their numeric block record ID.
    public func unblock(id blockID: Int) async throws {
        try await client.unblockUser(id: blockID)
    }

    /// Unblocks an `AO3Blockable` user using its stored `unblockActionID`.
    public func unblock<User: AO3Blockable>(_ target: User) async throws {
        try await client.unblockUser(target: target)
    }

    /// Mutes a user by username.
    public func mute(username: String) async throws {
        try await client.muteUser(username: username)
    }

    /// Mutes any `AO3AuthorModel` user (e.g., `AO3AuthorLink`, `AO3AuthorPseudLink`, `AO3AuthorMetadata`, `AO3PersonSearchResult`).
    public func mute<User: AO3AuthorModel>(_ target: User) async throws {
        try await client.muteUser(username: target.username)
    }

    /// Unmutes a user by their numeric mute record ID.
    public func unmute(id muteID: Int) async throws {
        try await client.unmuteUser(id: muteID)
    }

    /// Unmutes an `AO3Mutable` user using its stored `unmuteActionID`.
    public func unmute<User: AO3Mutable>(_ target: User) async throws {
        try await client.unmuteUser(target: target)
    }

    // MARK: Favorite Tags

    /// Fetches the authenticated user's favorite tags (up to 20).
    public func favoriteTags(
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) async throws -> AO3Loaded<[AO3FavoriteTag]> {
        try await client.fetchFavoriteTags(fallbackStrategy: fallbackStrategy)
    }

    /// Adds a canonical tag by name to the user's favorite tags.
    public func addFavoriteTag(named tagName: String) async throws {
        try await client.addFavoriteTag(named: tagName)
    }

    /// Adds any `AO3TagModel` to the user's favorite tags.
    public func addFavoriteTag<Tag: AO3TagModel>(_ tag: Tag) async throws {
        try await client.addFavoriteTag(named: tag.tagName)
    }

    /// Removes a tag by name from the user's favorite tags.
    public func removeFavoriteTag(named tagName: String) async throws {
        try await client.removeFavoriteTag(named: tagName)
    }

    /// Removes any `AO3TagModel` from the user's favorite tags.
    public func removeFavoriteTag<Tag: AO3TagModel>(_ tag: Tag) async throws {
        try await client.removeFavoriteTag(named: tag.tagName)
    }

    /// Removes an `AO3FavoritableTag` using its stored favorite record ID when available.
    public func removeFavoriteTag<Tag: AO3FavoritableTag>(_ tag: Tag) async throws {
        if let recordID = tag.favoriteRecordID {
            try await client.removeFavoriteTag(recordID: recordID)
        } else {
            try await client.removeFavoriteTag(named: tag.tagName)
        }
    }

    /// Toggles favorite status for an `AO3FavoritableTag`.
    public func toggleFavoriteTag<Tag: AO3FavoritableTag>(_ tag: Tag) async throws {
        if tag.isFavorited {
            try await removeFavoriteTag(tag)
        } else {
            try await addFavoriteTag(tag)
        }
    }

    // MARK: Site Skins (Deprecated — moved to `client.skins`)

    /// Fetches a single page of public AO3 site skins (`/skins`).
    @available(*, deprecated, message: "Use `client.skins.publicPage(page:fallbackStrategy:)` instead.")
    public func publicSkinsPage(
        page: Int = 1,
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) async throws -> AO3Loaded<AO3PaginatedResult<AO3Skin>> {
        try await client.skins.publicPage(page: page, fallbackStrategy: fallbackStrategy)
    }

    /// Fetches public AO3 site skins across pages up to `maxPages`.
    @available(*, deprecated, message: "Use `client.skins.allPublic(maxPages:fallbackStrategy:progressHandler:)` instead.")
    public func allPublicSkins(
        maxPages: AO3PageLimit = .pages(10),
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache,
        progressHandler: (@Sendable (_ currentPage: Int, _ totalPages: Int) -> Void)? = nil
    ) async throws -> AO3Loaded<[AO3Skin]> {
        try await client.skins.allPublic(
            maxPages: maxPages,
            fallbackStrategy: fallbackStrategy,
            progressHandler: progressHandler
        )
    }

    /// Fetches a single page of the authenticated user's custom site and work skins.
    @available(*, deprecated, message: "Use `client.skins.userPage(page:fallbackStrategy:)` instead.")
    public func userSkinsPage(
        page: Int = 1,
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) async throws -> AO3Loaded<AO3PaginatedResult<AO3Skin>> {
        try await client.skins.userPage(page: page, fallbackStrategy: fallbackStrategy)
    }

    /// Fetches the authenticated user's custom skins across pages up to `maxPages`.
    @available(*, deprecated, message: "Use `client.skins.allUser(maxPages:fallbackStrategy:progressHandler:)` instead.")
    public func allUserSkins(
        maxPages: AO3PageLimit = .pages(10),
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache,
        progressHandler: (@Sendable (_ currentPage: Int, _ totalPages: Int) -> Void)? = nil
    ) async throws -> AO3Loaded<[AO3Skin]> {
        try await client.skins.allUser(
            maxPages: maxPages,
            fallbackStrategy: fallbackStrategy,
            progressHandler: progressHandler
        )
    }

    /// Activates a site skin by numeric ID (`POST /skins/:id/set`).
    @available(*, deprecated, message: "Use `client.skins.set(id:)` instead.")
    public func setSkin(id skinID: Int) async throws {
        try await client.skins.set(id: skinID)
    }

    /// Activates a site skin for any `AO3SkinModel`.
    @available(*, deprecated, message: "Use `client.skins.set(_:)` instead.")
    public func setSkin<Skin: AO3SkinModel>(_ skin: Skin) async throws {
        try await client.skins.set(skin)
    }

    /// Reverts the account to AO3's default site skin (`POST /skins/unset`).
    @available(*, deprecated, message: "Use `client.skins.unset()` instead.")
    public func unsetSkin() async throws {
        try await client.skins.unset()
    }

    /// Fetches full skin details (including CSS) by numeric skin ID (`/skins/:id`).
    @available(*, deprecated, message: "Use `client.skins.details(for:fallbackStrategy:)` instead.")
    public func skinDetails(
        for skinID: Int,
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) async throws -> AO3Loaded<AO3SkinDetails> {
        try await client.skins.details(for: skinID, fallbackStrategy: fallbackStrategy)
    }

    /// Fetches full skin details for any `AO3SkinModel`.
    @available(*, deprecated, message: "Use `client.skins.details(for:fallbackStrategy:)` instead.")
    public func skinDetails<Skin: AO3SkinModel>(
        for skin: Skin,
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) async throws -> AO3Loaded<AO3SkinDetails> {
        try await client.skins.details(for: skin, fallbackStrategy: fallbackStrategy)
    }

    /// Previews a site skin for the current session without saving it to preferences (`GET /skins/:id/preview`).
    @available(*, deprecated, message: "Use `client.skins.preview(id:)` instead.")
    public func previewSkin(id skinID: Int) async throws {
        try await client.skins.preview(id: skinID)
    }

    /// Previews any `AO3SkinModel` for the current session.
    @available(*, deprecated, message: "Use `client.skins.preview(_:)` instead.")
    public func previewSkin<Skin: AO3SkinModel>(_ skin: Skin) async throws {
        try await client.skins.preview(skin)
    }

    /// Creates a new site or work skin (`POST /skins`), returning the created skin ID if parsed.
    @available(*, deprecated, message: "Use `client.skins.create(_:)` instead.")
    @discardableResult
    public func createSkin(_ draft: AO3SkinDraft) async throws -> Int? {
        try await client.skins.create(draft)
    }

    /// Updates an existing custom skin by ID (`PATCH /skins/:id`).
    @available(*, deprecated, message: "Use `client.skins.update(id:draft:)` instead.")
    public func updateSkin(id skinID: Int, draft: AO3SkinDraft) async throws {
        try await client.skins.update(id: skinID, draft: draft)
    }

    /// Updates an existing custom skin for any `AO3SkinModel`.
    @available(*, deprecated, message: "Use `client.skins.update(_:draft:)` instead.")
    public func updateSkin<Skin: AO3SkinModel>(_ skin: Skin, draft: AO3SkinDraft) async throws {
        try await client.skins.update(skin, draft: draft)
    }

    /// Permanently deletes a custom skin by ID (`DELETE /skins/:id`).
    @available(*, deprecated, message: "Use `client.skins.delete(id:)` instead.")
    public func deleteSkin(id skinID: Int) async throws {
        try await client.skins.delete(id: skinID)
    }

    /// Permanently deletes a custom skin for any `AO3SkinModel`.
    @available(*, deprecated, message: "Use `client.skins.delete(_:)` instead.")
    public func deleteSkin<Skin: AO3SkinModel>(_ skin: Skin) async throws {
        try await client.skins.delete(skin)
    }

    // MARK: User Preferences

    /// Fetches the authenticated user's account preferences (`/users/:username/preferences`).
    public func preferences(
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) async throws -> AO3Loaded<AO3UserPreferences> {
        try await client.fetchUserPreferences(fallbackStrategy: fallbackStrategy)
    }

    /// Saves updated account preferences (`PATCH /users/:username/preferences`).
    public func updatePreferences(_ preferences: AO3UserPreferences) async throws {
        try await client.updateUserPreferences(preferences)
    }

    // MARK: Author & User Dashboard (Drafts, Collected Works, Collections, Related Works, Creatorships)

    /// Fetches a single page of the user's unposted draft works (`/users/:username/works/drafts`).
    public func draftsPage(
        page: Int = 1,
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) async throws -> AO3Loaded<AO3PaginatedResult<AO3FicPreview>> {
        let username = try await client.resolveCurrentUsername()
        return try await client.fetchPaginated(
            endpoint: .user(username: username, route: .worksSub(.drafts)),
            page: page,
            fallbackStrategy: fallbackStrategy,
            parser: AO3Parser.parseFicPreviews
        )
    }

    /// Fetches the user's unposted draft works across pages up to `maxPages`.
    public func allDrafts(
        maxPages: AO3PageLimit = .pages(10),
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache,
        progressHandler: (@Sendable (_ currentPage: Int, _ totalPages: Int) -> Void)? = nil
    ) async throws -> AO3Loaded<[AO3FicPreview]> {
        let username = try await client.resolveCurrentUsername()
        return try await client.fetchAllItems(
            endpoint: .user(username: username, route: .worksSub(.drafts)),
            maxPages: maxPages,
            progressHandler: progressHandler,
            fallbackStrategy: fallbackStrategy,
            parser: AO3Parser.parseFicPreviews
        )
    }

    /// Fetches a single page of the user's works that belong to collections (`/users/:username/works/collected`).
    public func collectedWorksPage(
        page: Int = 1,
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) async throws -> AO3Loaded<AO3PaginatedResult<AO3FicPreview>> {
        let username = try await client.resolveCurrentUsername()
        return try await client.fetchPaginated(
            endpoint: .user(username: username, route: .worksSub(.collected)),
            page: page,
            fallbackStrategy: fallbackStrategy,
            parser: AO3Parser.parseFicPreviews
        )
    }

    /// Fetches the user's collected works across pages up to `maxPages`.
    public func allCollectedWorks(
        maxPages: AO3PageLimit = .pages(10),
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache,
        progressHandler: (@Sendable (_ currentPage: Int, _ totalPages: Int) -> Void)? = nil
    ) async throws -> AO3Loaded<[AO3FicPreview]> {
        let username = try await client.resolveCurrentUsername()
        return try await client.fetchAllItems(
            endpoint: .user(username: username, route: .worksSub(.collected)),
            maxPages: maxPages,
            progressHandler: progressHandler,
            fallbackStrategy: fallbackStrategy,
            parser: AO3Parser.parseFicPreviews
        )
    }

    /// Fetches a single page of collections owned or joined by the authenticated user.
    public func collectionsPage(
        page: Int = 1,
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) async throws -> AO3Loaded<AO3PaginatedResult<AO3CollectionPreview>> {
        let username = try await client.resolveCurrentUsername()
        return try await client.fetchPaginated(
            endpoint: .user(username: username, route: .collections),
            page: page,
            fallbackStrategy: fallbackStrategy,
            parser: AO3Parser.parseCollectionPreviews
        )
    }

    /// Fetches collections owned or joined by the authenticated user across pages up to `maxPages`.
    public func allCollections(
        maxPages: AO3PageLimit = .pages(10),
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache,
        progressHandler: (@Sendable (_ currentPage: Int, _ totalPages: Int) -> Void)? = nil
    ) async throws -> AO3Loaded<[AO3CollectionPreview]> {
        let username = try await client.resolveCurrentUsername()
        return try await client.fetchAllItems(
            endpoint: .user(username: username, route: .collections),
            maxPages: maxPages,
            progressHandler: progressHandler,
            fallbackStrategy: fallbackStrategy,
            parser: AO3Parser.parseCollectionPreviews
        )
    }

    /// Fetches related works (inspired-by / translation links) for the authenticated user.
    public func relatedWorks(
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) async throws -> AO3Loaded<[AO3RelatedWork]> {
        let username = try await client.resolveCurrentUsername()
        return try await client.fetchRelatedWorks(for: username, fallbackStrategy: fallbackStrategy)
    }

    /// Approves a pending related-work link by its ID.
    public func approveRelatedWork(id relatedWorkID: Int) async throws {
        try await client.approveRelatedWork(id: relatedWorkID)
    }

    /// Approves a pending `AO3RelatedWork` link.
    public func approveRelatedWork(_ relatedWork: AO3RelatedWork) async throws {
        try await client.approveRelatedWork(id: relatedWork.id)
    }

    /// Removes or rejects a related-work link by its ID.
    public func removeRelatedWork(id relatedWorkID: Int) async throws {
        try await client.removeRelatedWork(id: relatedWorkID)
    }

    /// Removes or rejects an `AO3RelatedWork` link.
    public func removeRelatedWork(_ relatedWork: AO3RelatedWork) async throws {
        try await client.removeRelatedWork(id: relatedWork.id)
    }

    /// Fetches pending co-creator invitations (`/users/:username/creatorships`).
    public func coCreatorRequests(
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) async throws -> AO3Loaded<[AO3CoCreatorRequest]> {
        try await client.fetchCoCreatorRequests(fallbackStrategy: fallbackStrategy)
    }

    /// Accepts (`true`) or rejects (`false`) one or more pending co-creator requests by ID.
    public func respondToCoCreatorRequests(ids: [Int], accept: Bool) async throws {
        try await client.respondToCoCreatorRequests(ids: ids, accept: accept)
    }

    /// Accepts or rejects a single `AO3CoCreatorRequest`.
    public func respondToCoCreatorRequest(_ request: AO3CoCreatorRequest, accept: Bool) async throws {
        try await client.respondToCoCreatorRequests(ids: [request.id], accept: accept)
    }

    // MARK: Gifts

    /// Toggles whether a gift work is refused or accepted (`POST /gifts/:id/toggle_rejected`).
    public func toggleGiftRejected(id giftID: Int) async throws {
        try await client.toggleGiftRejected(giftID: giftID)
    }

    // MARK: Profile & Pseuds Editing

    /// Fetches the current editable profile form values (`GET /users/:username/profile/edit`).
    public func profileDraft() async throws -> AO3ProfileDraft {
        try await client.fetchProfileDraft()
    }

    /// Updates the authenticated user's profile bio, title, and metadata (`PATCH /users/:username/profile`).
    public func updateProfile(_ draft: AO3ProfileDraft) async throws {
        try await client.updateProfile(draft)
    }

    /// Creates a new pseud on the authenticated user's account (`POST /users/:username/pseuds`).
    public func createPseud(_ draft: AO3PseudDraft) async throws {
        try await client.createPseud(draft)
    }

    /// Updates an existing pseud by its current name (`PATCH /users/:username/pseuds/:name`).
    public func updatePseud(named currentName: String, draft: AO3PseudDraft) async throws {
        try await client.updatePseud(named: currentName, draft: draft)
    }

    /// Updates an existing `AO3AuthorPseudLink`.
    public func updatePseud(_ pseud: AO3AuthorPseudLink, draft: AO3PseudDraft) async throws {
        try await client.updatePseud(named: pseud.pseudName, draft: draft)
    }

    /// Permanently deletes a pseud by name (`DELETE /users/:username/pseuds/:name`).
    public func deletePseud(named name: String) async throws {
        try await client.deletePseud(named: name)
    }

    /// Permanently deletes an `AO3AuthorPseudLink`.
    public func deletePseud(_ pseud: AO3AuthorPseudLink) async throws {
        try await client.deletePseud(named: pseud.pseudName)
    }

    // MARK: Collection Items (Approving / Rejecting Collection Invites)

    /// Fetches a single page of collection item invitations for the user's works (`/users/:username/collection_items`).
    public func collectionItemsPage(
        page: Int = 1,
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) async throws -> AO3Loaded<AO3PaginatedResult<AO3CollectionItem>> {
        let username = try await client.resolveCurrentUsername()
        return try await client.fetchPaginated(
            endpoint: .user(username: username, route: .collectionItems(.index)),
            page: page,
            fallbackStrategy: fallbackStrategy,
            parser: AO3Parser.parseUserCollectionItems
        )
    }

    /// Fetches collection item invitations across pages up to `maxPages`.
    public func allCollectionItems(
        maxPages: AO3PageLimit = .pages(10),
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache,
        progressHandler: (@Sendable (_ currentPage: Int, _ totalPages: Int) -> Void)? = nil
    ) async throws -> AO3Loaded<[AO3CollectionItem]> {
        let username = try await client.resolveCurrentUsername()
        return try await client.fetchAllItems(
            endpoint: .user(username: username, route: .collectionItems(.index)),
            maxPages: maxPages,
            progressHandler: progressHandler,
            fallbackStrategy: fallbackStrategy,
            parser: AO3Parser.parseUserCollectionItems
        )
    }

    /// Approves, rejects, or removes collection item invitations in bulk.
    public func updateCollectionItems(
        decisions: [Int: AO3CollectionItemStatus] = [:],
        removeIDs: [Int] = []
    ) async throws {
        try await client.updateUserCollectionItems(decisions: decisions, removeIDs: removeIDs)
    }

    // MARK: Credentials & Password Reset

    /// Requests an AO3 password reset email for the given username or email address.
    public func requestPasswordReset(loginOrEmail: String) async throws {
        try await client.requestPasswordReset(loginOrEmail: loginOrEmail)
    }

    /// Changes the authenticated user's password.
    public func changePassword(currentPassword: String, newPassword: String) async throws {
        try await client.changePassword(currentPassword: currentPassword, newPassword: newPassword)
    }

    /// Changes the authenticated user's email address.
    public func changeEmail(currentPassword: String, newEmail: String) async throws {
        try await client.changeEmail(currentPassword: currentPassword, newEmail: newEmail)
    }

    /// Changes the authenticated user's AO3 username.
    public func changeUsername(currentPassword: String, newUsername: String) async throws {
        try await client.changeUsername(currentPassword: currentPassword, newUsername: newUsername)
    }

    /// Resends the email confirmation link for a pending email change.
    public func reconfirmEmail() async throws {
        try await client.reconfirmEmail()
    }

    // MARK: Invite Queue & Invitations

    /// Adds an email address to AO3's public invitation queue (`POST /invite_requests`).
    @available(*, deprecated, message: "Use `client.site.requestInvitation(email:)` instead.")
    public func requestInvitation(email: String) async throws {
        try await client.site.requestInvitation(email: email)
    }

    /// Checks the invitation queue position and estimated send date for an email address.
    @available(*, deprecated, message: "Use `client.site.inviteQueueStatus(for:)` instead.")
    public func inviteQueueStatus(for email: String) async throws -> AO3InviteQueueStatus {
        try await client.site.inviteQueueStatus(for: email)
    }

    /// Fetches the authenticated user's available and sent AO3 invitations.
    public func invitations(
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) async throws -> AO3Loaded<[AO3Invitation]> {
        try await client.fetchUserInvitations(fallbackStrategy: fallbackStrategy)
    }

    /// Sends one of the authenticated user's available invitations to a friend's email address.
    public func inviteFriend(email: String) async throws {
        try await client.inviteFriend(email: email)
    }

    /// Requests additional invitations from AO3 support for the authenticated user.
    public func requestUserInvitations(quantity: Int, reason: String) async throws {
        try await client.requestUserInvitations(quantity: quantity, reason: reason)
    }

    // MARK: Challenge Dashboard (Signups, Assignments, Claims, Tag Sets, Nominations)

    /// Fetches a single page of the user's challenge signups (`/users/:username/signups`).
    public func signupsPage(
        page: Int = 1,
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) async throws -> AO3Loaded<AO3PaginatedResult<AO3ChallengeSignup>> {
        let username = try await client.resolveCurrentUsername()
        return try await client.fetchPaginated(
            endpoint: .user(username: username, route: .signups),
            page: page,
            fallbackStrategy: fallbackStrategy,
            parser: AO3Parser.parseUserSignups
        )
    }

    /// Fetches the user's challenge signups across pages up to `maxPages`.
    public func allSignups(
        maxPages: AO3PageLimit = .pages(10),
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache,
        progressHandler: (@Sendable (_ currentPage: Int, _ totalPages: Int) -> Void)? = nil
    ) async throws -> AO3Loaded<[AO3ChallengeSignup]> {
        let username = try await client.resolveCurrentUsername()
        return try await client.fetchAllItems(
            endpoint: .user(username: username, route: .signups),
            maxPages: maxPages,
            progressHandler: progressHandler,
            fallbackStrategy: fallbackStrategy,
            parser: AO3Parser.parseUserSignups
        )
    }

    /// Fetches a single page of the user's challenge assignments (`/users/:username/assignments`).
    public func assignmentsPage(
        page: Int = 1,
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) async throws -> AO3Loaded<AO3PaginatedResult<AO3ChallengeAssignment>> {
        let username = try await client.resolveCurrentUsername()
        return try await client.fetchPaginated(
            endpoint: .user(username: username, route: .assignments),
            page: page,
            fallbackStrategy: fallbackStrategy,
            parser: AO3Parser.parseUserAssignments
        )
    }

    /// Fetches the user's challenge assignments across pages up to `maxPages`.
    public func allAssignments(
        maxPages: AO3PageLimit = .pages(10),
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache,
        progressHandler: (@Sendable (_ currentPage: Int, _ totalPages: Int) -> Void)? = nil
    ) async throws -> AO3Loaded<[AO3ChallengeAssignment]> {
        let username = try await client.resolveCurrentUsername()
        return try await client.fetchAllItems(
            endpoint: .user(username: username, route: .assignments),
            maxPages: maxPages,
            progressHandler: progressHandler,
            fallbackStrategy: fallbackStrategy,
            parser: AO3Parser.parseUserAssignments
        )
    }

    /// Fetches a single page of the user's prompt meme claims (`/users/:username/claims`).
    public func claimsPage(
        page: Int = 1,
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) async throws -> AO3Loaded<AO3PaginatedResult<AO3ChallengeClaim>> {
        let username = try await client.resolveCurrentUsername()
        return try await client.fetchPaginated(
            endpoint: .user(username: username, route: .claims),
            page: page,
            fallbackStrategy: fallbackStrategy,
            parser: AO3Parser.parseUserClaims
        )
    }

    /// Fetches the user's prompt meme claims across pages up to `maxPages`.
    public func allClaims(
        maxPages: AO3PageLimit = .pages(10),
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache,
        progressHandler: (@Sendable (_ currentPage: Int, _ totalPages: Int) -> Void)? = nil
    ) async throws -> AO3Loaded<[AO3ChallengeClaim]> {
        let username = try await client.resolveCurrentUsername()
        return try await client.fetchAllItems(
            endpoint: .user(username: username, route: .claims),
            maxPages: maxPages,
            progressHandler: progressHandler,
            fallbackStrategy: fallbackStrategy,
            parser: AO3Parser.parseUserClaims
        )
    }

    /// Fetches a single page of tag sets owned or maintained by the user (`/users/:username/tag_sets`).
    public func tagSetsPage(
        page: Int = 1,
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) async throws -> AO3Loaded<AO3PaginatedResult<AO3TagSetPreview>> {
        let username = try await client.resolveCurrentUsername()
        return try await client.fetchPaginated(
            endpoint: .user(username: username, route: .tagSets),
            page: page,
            fallbackStrategy: fallbackStrategy,
            parser: AO3Parser.parseTagSets
        )
    }

    /// Fetches the user's tag sets across pages up to `maxPages`.
    public func allTagSets(
        maxPages: AO3PageLimit = .pages(10),
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache,
        progressHandler: (@Sendable (_ currentPage: Int, _ totalPages: Int) -> Void)? = nil
    ) async throws -> AO3Loaded<[AO3TagSetPreview]> {
        let username = try await client.resolveCurrentUsername()
        return try await client.fetchAllItems(
            endpoint: .user(username: username, route: .tagSets),
            maxPages: maxPages,
            progressHandler: progressHandler,
            fallbackStrategy: fallbackStrategy,
            parser: AO3Parser.parseTagSets
        )
    }

    /// Fetches a single page of the user's tag set nominations (`/users/:username/nominations`).
    public func nominationsPage(
        page: Int = 1,
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) async throws -> AO3Loaded<AO3PaginatedResult<AO3TagSetNomination>> {
        let username = try await client.resolveCurrentUsername()
        return try await client.fetchPaginated(
            endpoint: .user(username: username, route: .nominations),
            page: page,
            fallbackStrategy: fallbackStrategy,
            parser: AO3Parser.parseUserNominations
        )
    }

    /// Fetches the user's tag set nominations across pages up to `maxPages`.
    public func allNominations(
        maxPages: AO3PageLimit = .pages(10),
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache,
        progressHandler: (@Sendable (_ currentPage: Int, _ totalPages: Int) -> Void)? = nil
    ) async throws -> AO3Loaded<[AO3TagSetNomination]> {
        let username = try await client.resolveCurrentUsername()
        return try await client.fetchAllItems(
            endpoint: .user(username: username, route: .nominations),
            maxPages: maxPages,
            progressHandler: progressHandler,
            fallbackStrategy: fallbackStrategy,
            parser: AO3Parser.parseUserNominations
        )
    }

    // MARK: - AsyncSequence Pagination

    /// Streams pages of inbox notifications lazily one page at a time (`/users/:username/inbox`).
    public func inboxPages(
        startingAt startPage: Int = 1,
        maxPages: AO3PageLimit = .unlimited,
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) -> AO3PageSequence<AO3Notification> {
        AO3PageSequence(startingAt: startPage, maxPages: maxPages) { [self] page in
            try await self.inboxPage(page: page, fallbackStrategy: fallbackStrategy)
        }
    }

    /// Streams pages of reading history or Marked for Later items lazily one page at a time.
    public func historyPages(
        showMarkedForLater: Bool = false,
        startingAt startPage: Int = 1,
        maxPages: AO3PageLimit = .unlimited,
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) -> AO3PageSequence<AO3HistoryFicPreview> {
        AO3PageSequence(startingAt: startPage, maxPages: maxPages) { [self] page in
            try await self.historyPage(showMarkedForLater: showMarkedForLater, page: page, fallbackStrategy: fallbackStrategy)
        }
    }

    /// Streams pages of active subscriptions lazily one page at a time, optionally filtered by type.
    public func subscriptionsPages(
        filter: AO3SubscriptionFilter? = nil,
        startingAt startPage: Int = 1,
        maxPages: AO3PageLimit = .unlimited,
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) -> AO3PageSequence<AO3Subscription> {
        AO3PageSequence(startingAt: startPage, maxPages: maxPages) { [self] page in
            try await self.subscriptionsPage(filter: filter, page: page, fallbackStrategy: fallbackStrategy)
        }
    }

    /// Streams pages of the user's muted or blocked accounts list lazily one page at a time.
    public func moderationListPages(
        _ type: AO3ModerationListType,
        startingAt startPage: Int = 1,
        maxPages: AO3PageLimit = .unlimited,
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) -> AO3PageSequence<AO3MutedBlockedLink> {
        AO3PageSequence(startingAt: startPage, maxPages: maxPages) { [self] page in
            try await self.moderationListPage(type, page: page, fallbackStrategy: fallbackStrategy)
        }
    }

    /// Streams pages of public AO3 site skins lazily one page at a time.
    @available(*, deprecated, message: "Use `client.skins.publicPages(startingAt:maxPages:fallbackStrategy:)` instead.")
    public func publicSkinsPages(
        startingAt startPage: Int = 1,
        maxPages: AO3PageLimit = .unlimited,
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) -> AO3PageSequence<AO3Skin> {
        client.skins.publicPages(startingAt: startPage, maxPages: maxPages, fallbackStrategy: fallbackStrategy)
    }

    /// Streams pages of the authenticated user's custom site and work skins lazily one page at a time.
    @available(*, deprecated, message: "Use `client.skins.userPages(startingAt:maxPages:fallbackStrategy:)` instead.")
    public func userSkinsPages(
        startingAt startPage: Int = 1,
        maxPages: AO3PageLimit = .unlimited,
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) -> AO3PageSequence<AO3Skin> {
        client.skins.userPages(startingAt: startPage, maxPages: maxPages, fallbackStrategy: fallbackStrategy)
    }

    /// Streams pages of the user's unposted draft works lazily one page at a time.
    public func draftsPages(
        startingAt startPage: Int = 1,
        maxPages: AO3PageLimit = .unlimited,
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) -> AO3PageSequence<AO3FicPreview> {
        AO3PageSequence(startingAt: startPage, maxPages: maxPages) { [self] page in
            try await self.draftsPage(page: page, fallbackStrategy: fallbackStrategy)
        }
    }

    /// Streams pages of the user's works that belong to collections lazily one page at a time.
    public func collectedWorksPages(
        startingAt startPage: Int = 1,
        maxPages: AO3PageLimit = .unlimited,
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) -> AO3PageSequence<AO3FicPreview> {
        AO3PageSequence(startingAt: startPage, maxPages: maxPages) { [self] page in
            try await self.collectedWorksPage(page: page, fallbackStrategy: fallbackStrategy)
        }
    }

    /// Streams pages of collections owned or joined by the authenticated user lazily one page at a time.
    public func collectionsPages(
        startingAt startPage: Int = 1,
        maxPages: AO3PageLimit = .unlimited,
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) -> AO3PageSequence<AO3CollectionPreview> {
        AO3PageSequence(startingAt: startPage, maxPages: maxPages) { [self] page in
            try await self.collectionsPage(page: page, fallbackStrategy: fallbackStrategy)
        }
    }

    /// Streams pages of collection item invitations for the user's works lazily one page at a time.
    public func collectionItemsPages(
        startingAt startPage: Int = 1,
        maxPages: AO3PageLimit = .unlimited,
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) -> AO3PageSequence<AO3CollectionItem> {
        AO3PageSequence(startingAt: startPage, maxPages: maxPages) { [self] page in
            try await self.collectionItemsPage(page: page, fallbackStrategy: fallbackStrategy)
        }
    }

    /// Streams pages of the user's challenge signups lazily one page at a time.
    public func signupsPages(
        startingAt startPage: Int = 1,
        maxPages: AO3PageLimit = .unlimited,
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) -> AO3PageSequence<AO3ChallengeSignup> {
        AO3PageSequence(startingAt: startPage, maxPages: maxPages) { [self] page in
            try await self.signupsPage(page: page, fallbackStrategy: fallbackStrategy)
        }
    }

    /// Streams pages of the user's challenge assignments lazily one page at a time.
    public func assignmentsPages(
        startingAt startPage: Int = 1,
        maxPages: AO3PageLimit = .unlimited,
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) -> AO3PageSequence<AO3ChallengeAssignment> {
        AO3PageSequence(startingAt: startPage, maxPages: maxPages) { [self] page in
            try await self.assignmentsPage(page: page, fallbackStrategy: fallbackStrategy)
        }
    }

    /// Streams pages of the user's prompt meme claims lazily one page at a time.
    public func claimsPages(
        startingAt startPage: Int = 1,
        maxPages: AO3PageLimit = .unlimited,
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) -> AO3PageSequence<AO3ChallengeClaim> {
        AO3PageSequence(startingAt: startPage, maxPages: maxPages) { [self] page in
            try await self.claimsPage(page: page, fallbackStrategy: fallbackStrategy)
        }
    }

    /// Streams pages of tag sets owned or maintained by the user lazily one page at a time.
    public func tagSetsPages(
        startingAt startPage: Int = 1,
        maxPages: AO3PageLimit = .unlimited,
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) -> AO3PageSequence<AO3TagSetPreview> {
        AO3PageSequence(startingAt: startPage, maxPages: maxPages) { [self] page in
            try await self.tagSetsPage(page: page, fallbackStrategy: fallbackStrategy)
        }
    }

    /// Streams pages of the user's tag set nominations lazily one page at a time.
    public func nominationsPages(
        startingAt startPage: Int = 1,
        maxPages: AO3PageLimit = .unlimited,
        fallbackStrategy: AO3CacheFallbackStrategy = .useCache
    ) -> AO3PageSequence<AO3TagSetNomination> {
        AO3PageSequence(startingAt: startPage, maxPages: maxPages) { [self] page in
            try await self.nominationsPage(page: page, fallbackStrategy: fallbackStrategy)
        }
    }
}
