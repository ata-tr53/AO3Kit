//
//  AO3EndpointRoute.swift
//  AO3Kit
//
//  Created by İsmail Ata Bayraktutan on 4.12.2026.
//

import Foundation

public protocol AO3EndpointRoute: Equatable, Sendable, Codable, Hashable, AO3Cachable {
    var pathSuffix: String { get }
}

public protocol AO3Cachable {
    var cacheKey: String { get }
    var relatedEndpoints: [(relation: AO3CacheRelation, endpoint: AO3Endpoint)] { get }
    var cacheSensitivity: AO3CacheSensitivity { get }
}

// MARK: - Cache Relation

/// Determines cache invalidation priority for endpoints related to a mutated or invalidated entry.
public enum AO3CacheRelation: Int, Sendable, Equatable, Hashable, Codable, CaseIterable, Comparable {
    /// Tightly coupled views or direct aliases of the exact same resource; should be invalidated as soon as the main item is invalidated.
    case immediate = 0
    /// Directly connected parent, child, or sibling resources (e.g., a work's comments/bookmarks or a user's dashboard); invalidate on standard cascades.
    case secondary = 1
    /// Broad index, feed, or aggregate listings loosely affected by the change (e.g., global works/bookmarks indexes or user stats); invalidate only on deep sweeps.
    case indirect = 2

    public static func < (lhs: AO3CacheRelation, rhs: AO3CacheRelation) -> Bool {
        lhs.rawValue < rhs.rawValue
    }
}

// MARK: - Default Route Conformances

public extension AO3EndpointRoute {
    /// Derives a readable, filesystem-safe cache key segment from `pathSuffix`.
    /// Routes with ambiguous `pathSuffix` values (e.g., query-parameter variants) override this explicitly.
    var cacheKey: String {
        let cleaned = pathSuffix
            .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            .replacingOccurrences(of: "/", with: "-")
            .ao3CacheKeySafe
        return cleaned.isEmpty ? "main" : cleaned
    }

    /// Sub-routes generally lack parent resource IDs; parent-scoped relationships are defined on `AO3Endpoint`.
    var relatedEndpoints: [(relation: AO3CacheRelation, endpoint: AO3Endpoint)] {
        []
    }

    /// Defaults to `.public`; sensitive routes override this explicitly.
    var cacheSensitivity: AO3CacheSensitivity {
        .public
    }
}

// MARK: - Explicit CacheKey Overrides for Routes with Ambiguous pathSuffix

extension AO3ResourceAction {
    public var cacheKey: String {
        switch self {
        case .index: return "index"
        case .new: return "new"
        case .show(let id): return "show-\(String(describing: id).ao3CacheKeySafe)"
        case .edit(let id): return "edit-\(String(describing: id).ao3CacheKeySafe)"
        }
    }

    public var cacheSensitivity: AO3CacheSensitivity {
        switch self {
        case .index, .show: return .public
        case .new, .edit: return .sensitive
        }
    }
}

extension AO3WorkRoute {
    public var cacheKey: String {
        switch self {
        case .main: return "main"
        case .fullWork: return "fullWork"
        case .chapter(let id): return "chapters-\(id)"
        case .chapters(let route): return "chapters-\(route.cacheKey)"
        case .bookmarks(let action): return "bookmarks-\(action.cacheKey)"
        case .collections(let action): return "collections-\(action.cacheKey)"
        case .collectionItems(let action): return "collection_items-\(action.cacheKey)"
        case .comments(let route): return "comments-\(route.cacheKey)"
        default:
            let cleaned = pathSuffix
                .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
                .replacingOccurrences(of: "/", with: "-")
                .ao3CacheKeySafe
            return cleaned.isEmpty ? "main" : cleaned
        }
    }
}

extension AO3UserRoute {
    public var cacheKey: String {
        switch self {
        case .dashboard: return "dashboard"
        case .history(let showToRead):
            return showToRead ? "readings-to_read" : "readings"
        case .confirmMute(let target):
            return target.map { "muted-users-confirm_mute-\($0.ao3CacheKeySafe)" } ?? "muted-users-confirm_mute"
        case .confirmBlock(let target):
            return target.map { "blocked-users-confirm_block-\($0.ao3CacheKeySafe)" } ?? "blocked-users-confirm_block"
        case .bookmarks(let action): return "bookmarks-\(action.cacheKey)"
        case .pseudWorks(let name, let action): return "pseuds-\(name.ao3CacheKeySafe)-works-\(action.cacheKey)"
        case .pseudSeries(let name, let action): return "pseuds-\(name.ao3CacheKeySafe)-series-\(action.cacheKey)"
        case .pseudBookmarks(let name, let action): return "pseuds-\(name.ao3CacheKeySafe)-bookmarks-\(action.cacheKey)"
        case .relatedWorks(let action): return "related_works-\(action.cacheKey)"
        default:
            let cleaned = pathSuffix
                .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
                .replacingOccurrences(of: "/", with: "-")
                .ao3CacheKeySafe
            return cleaned.isEmpty ? "dashboard" : cleaned
        }
    }
}

extension AO3NewsRoute {
    public var cacheKey: String {
        switch self {
        case .main: return "main"
        case .drafts: return "drafts"
        case .new: return "new"
        case .edit: return "edit"
        case .post: return "post"
        case .preview: return "preview"
        case .comments(let route): return "comments-\(route.cacheKey)"
        case .kudos: return "kudos"
        }
    }
}

extension AO3AdminCreationAction {
    public var cacheKey: String {
        switch self {
        case .destroy: return "destroy"
        case .hide: return "hide"
        case .setSpam: return "set_spam"
        case .confirmRemovePseud: return "confirm_remove_pseud"
        case .removePseud: return "remove_pseud"
        }
    }

    public var cacheSensitivity: AO3CacheSensitivity { .sensitive }
}

// MARK: - Explicit CacheSensitivity Overrides for Routes

extension AO3WorkRoute {
    public var cacheSensitivity: AO3CacheSensitivity {
        switch self {
        case .main, .fullWork, .navigate, .share, .hitCount, .kudos, .chapter:
            return .public
        case .bookmarks(let action):
            return action.cacheSensitivity
        case .collections(let action):
            return action.cacheSensitivity
        case .collectionItems(let action):
            return action.cacheSensitivity
        case .chapters(let route):
            return route.cacheSensitivity
        case .comments(let route):
            return route.cacheSensitivity
        case .edit, .preview, .post, .postDraft, .removeUserCreatorship,
             .editTags, .updateTags, .markForLater, .markAsRead,
             .confirmDelete, .troubleshooting:
            return .sensitive
        }
    }
}

extension AO3WorkChaptersRoute {
    public var cacheSensitivity: AO3CacheSensitivity {
        switch self {
        case .index, .show:
            return .public
        case .comments(_, let action):
            return action.cacheSensitivity
        case .new, .manage, .updatePositions, .edit, .preview, .post, .confirmDelete:
            return .sensitive
        }
    }
}

extension AO3ModeratedCommentsRoute {
    public var cacheSensitivity: AO3CacheSensitivity {
        switch self {
        case .index, .show:
            return .public
        case .new, .unreviewed, .reviewAll, .edit, .approve, .reject:
            return .sensitive
        }
    }
}

extension AO3ChapterRoute {
    public var cacheSensitivity: AO3CacheSensitivity {
        switch self {
        case .main:
            return .public
        case .comments(let action):
            return action.cacheSensitivity
        case .edit, .preview, .post, .removeUserCreatorship:
            return .sensitive
        }
    }
}

extension AO3WorksCollectionRoute {
    public var cacheSensitivity: AO3CacheSensitivity {
        switch self {
        case .index, .cleanWorkSearchParams, .collected:
            return .public
        case .new, .import, .drafts, .editMultiple, .confirmDeleteMultiple, .deleteMultiple, .updateMultiple:
            return .sensitive
        }
    }
}

extension AO3UsersCollectionRoute {
    public var cacheSensitivity: AO3CacheSensitivity {
        switch self {
        case .index:
            return .public
        case .login, .logout, .signUp, .editRegistration, .cancelRegistration, .password:
            return .sensitive
        }
    }
}

extension AO3UserWorksRoute {
    public var cacheSensitivity: AO3CacheSensitivity {
        switch self {
        case .collected, .show:
            return .public
        case .drafts, .showMultiple, .editMultiple, .updateMultiple, .deleteMultiple, .new, .edit:
            return .sensitive
        }
    }
}

extension AO3UserSeriesRoute {
    public var cacheSensitivity: AO3CacheSensitivity {
        switch self {
        case .show:
            return .public
        case .serialWorks(_, let action):
            return action.cacheSensitivity
        case .new, .edit, .manage:
            return .sensitive
        }
    }
}

extension AO3UserCommentsRoute {
    public var cacheSensitivity: AO3CacheSensitivity {
        switch self {
        case .index, .show:
            return .public
        case .new, .edit, .approve, .reject:
            return .sensitive
        }
    }
}

extension AO3UserRoute {
    public var cacheSensitivity: AO3CacheSensitivity {
        switch self {
        case .dashboard, .profile, .profilePseuds, .works, .series, .gifts,
             .allPseuds, .pseud, .tagSets, .collections:
            return .public
        case .worksSub(let route):
            return route.cacheSensitivity
        case .seriesSub(let route):
            return route.cacheSensitivity
        case .bookmarks(let action),
             .pseudWorks(_, let action),
             .pseudSeries(_, let action),
             .pseudBookmarks(_, let action),
             .relatedWorks(let action):
            return action.cacheSensitivity
        case .comments(let route):
            return route.cacheSensitivity
        case .editProfile,
             .changeEmail, .confirmChangeEmail, .changedEmail,
             .changePassword, .changedPassword,
             .changeUsername, .changedUsername,
             .endFirstLogin, .endBanner, .endTosPrompt, .reconfirmEmail,
             .subscriptions, .deleteSubscription, .confirmDeleteAllSubscriptions, .deleteAllSubscriptions,
             .newPseud, .editPseud,
             .muted, .confirmMute, .muteItem, .confirmUnmute,
             .blocked, .confirmBlock, .blockItem, .confirmUnblock,
             .favoriteTags, .deleteFavoriteTag,
             .history, .newHistoryItem, .historyItem, .editHistoryItem, .clearHistory, .clearHistoryAction,
             .inbox, .inboxAction,
             .stats, .preferences, .skins,
             .nominations, .assignments, .claims, .signups,
             .collectionItems, .creatorships, .externalAuthors, .invitations:
            return .sensitive
        }
    }
}

extension AO3NewsRoute {
    public var cacheSensitivity: AO3CacheSensitivity {
        switch self {
        case .main, .kudos:
            return .public
        case .comments(let route):
            return route.cacheSensitivity
        case .drafts, .new, .edit, .post, .preview:
            return .sensitive
        }
    }
}

// MARK: - AO3Endpoint: AO3Cachable

extension AO3Endpoint: AO3Cachable {
    public var cacheSensitivity: AO3CacheSensitivity {
        switch self {
        case .work(_, let route): return route.cacheSensitivity
        case .user(_, let route): return route.cacheSensitivity
        case .chapter(_, let route): return route.cacheSensitivity
        case .worksCollection(let route): return route.cacheSensitivity
        case .usersCollection(let route): return route.cacheSensitivity
        case .news(_, let route): return route.cacheSensitivity
        case .relatedWork(let action), .serialWork(let action), .knownIssue(let action): return action.cacheSensitivity
        case .invitation, .userInviteRequest, .inviteRequest,
             .signup, .claim, .completeClaim, .activate, .orphan,
             .abuseReport, .support, .openDoors, .apiV2, .admin, .admins:
            return .sensitive
        default:
            return .public
        }
    }
    public var cacheKey: String {
        let rawKey: String
        switch self {
        case .work(let id, let route):
            rawKey = "work-\(id)-\(route.cacheKey)"
        case .user(let username, let route):
            rawKey = "user-\(username.ao3CacheKeySafe)-\(route.cacheKey)"
        case .collection(let name, let route):
            rawKey = "collection-\(name.ao3CacheKeySafe)-\(route.cacheKey)"
        case .tag(let name, let route):
            rawKey = "tag-\(name.ao3CacheKeySafe)-\(route.cacheKey)"
        case .series(let id, let route):
            rawKey = "series-\(id)-\(route.cacheKey)"
        case .chapter(let id, let route):
            rawKey = "chapter-\(id)-\(route.cacheKey)"
        case .commentThread(let id):
            rawKey = "commentThread-\(id)"

        case .worksCollection(let route):
            rawKey = "worksCollection-\(route.cacheKey)"
        case .chaptersCollection(let route):
            rawKey = "chaptersCollection-\(route.cacheKey)"
        case .usersCollection(let route):
            rawKey = "usersCollection-\(route.cacheKey)"
        case .collectionsIndex(let route):
            rawKey = "collectionsIndex-\(route.cacheKey)"
        case .tagsCollection(let route):
            rawKey = "tagsCollection-\(route.cacheKey)"
        case .seriesCollection(let route):
            rawKey = "seriesCollection-\(route.cacheKey)"
        case .bookmarks(let route):
            rawKey = "bookmarks-\(route.cacheKey)"
        case .comments(let route):
            rawKey = "comments-\(route.cacheKey)"
        case .people(let route):
            rawKey = "people-\(route.cacheKey)"
        case .kudos:
            rawKey = "kudos"

        case .worksSearch(let queryItems):
            let q = queryItems.ao3CacheKey
            rawKey = q.isEmpty ? "worksSearch" : "worksSearch-\(q)"
        case .tagsSearch(let queryItems):
            let q = queryItems.ao3CacheKey
            rawKey = q.isEmpty ? "tagsSearch" : "tagsSearch-\(q)"
        case .bookmarksSearch(let queryItems):
            let q = queryItems.ao3CacheKey
            rawKey = q.isEmpty ? "bookmarksSearch" : "bookmarksSearch-\(q)"
        case .peopleSearch(let queryItems):
            let q = queryItems.ao3CacheKey
            rawKey = q.isEmpty ? "peopleSearch" : "peopleSearch-\(q)"
        case .autocomplete(let type, let queryItems):
            let q = queryItems.ao3CacheKey
            let typeKey = type.rawValue.ao3CacheKeySafe
            rawKey = q.isEmpty ? "autocomplete-\(typeKey)" : "autocomplete-\(typeKey)-\(q)"

        case .media(let route):
            rawKey = "media-\(route.cacheKey)"
        case .fandom(let route):
            rawKey = "fandom-\(route.cacheKey)"
        case .tagWrangling(let route):
            rawKey = "tagWrangling-\(route.cacheKey)"
        case .tagWrangler(let route):
            rawKey = "tagWrangler-\(route.cacheKey)"
        case .unsortedTags(let route):
            rawKey = "unsortedTags-\(route.cacheKey)"
        case .tagSet(let route):
            rawKey = "tagSet-\(route.cacheKey)"
        case .tagNomination(let id):
            rawKey = "tagNomination-\(id)"
        case .tagWranglingRequests(let route):
            rawKey = "tagWranglingRequests-\(route.cacheKey)"
        case .wranglingGuidelines(let route):
            rawKey = "wranglingGuidelines-\(route.cacheKey)"

        case .externalWork(let route):
            rawKey = "externalWork-\(route.cacheKey)"
        case .relatedWork(let action):
            rawKey = "relatedWork-\(action.cacheKey)"
        case .serialWork(let action):
            rawKey = "serialWork-\(action.cacheKey)"
        case .externalAuthor(let route):
            rawKey = "externalAuthor-\(route.cacheKey)"
        case .gift(let route):
            rawKey = "gift-\(route.cacheKey)"
        case .challenge(let route):
            rawKey = "challenge-\(route.cacheKey)"

        case .invitation(let action):
            rawKey = "invitation-\(action.cacheKey)"
        case .userInviteRequest(let route):
            rawKey = "userInviteRequest-\(route.cacheKey)"
        case .inviteRequest(let route):
            rawKey = "inviteRequest-\(route.cacheKey)"
        case .signup(let invitationToken):
            rawKey = "signup-\(invitationToken?.ao3CacheKeySafe ?? "default")"
        case .claim(let invitationToken):
            rawKey = "claim-\(invitationToken.ao3CacheKeySafe)"
        case .completeClaim(let invitationToken):
            rawKey = "completeClaim-\(invitationToken.ao3CacheKeySafe)"
        case .activate(let id):
            rawKey = "activate-\(id.ao3CacheKeySafe)"
        case .orphan(let route):
            rawKey = "orphan-\(route.cacheKey)"

        case .skin(let route):
            rawKey = "skin-\(route.cacheKey)"
        case .news(let id, let route):
            rawKey = id.map { "news-\($0)-\(route.cacheKey)" } ?? "news-\(route.cacheKey)"
        case .knownIssue(let action):
            rawKey = "knownIssue-\(action.cacheKey)"
        case .faq(let route):
            rawKey = "faq-\(route.cacheKey)"
        case .help(let page):
            rawKey = "help-\(page.ao3CacheKeySafe)"
        case .abuseReport(let route):
            rawKey = "abuseReport-\(route.cacheKey)"
        case .support:
            rawKey = "support"
        case .redirect(let doRedirect):
            rawKey = doRedirect ? "redirect-do" : "redirect"
        case .menu(let route):
            rawKey = "menu-\(route.cacheKey)"
        case .staticPage(let page):
            rawKey = "staticPage-\(page.cacheKey)"
        case .error(let route):
            rawKey = "error-\(route.cacheKey)"

        case .language(let route):
            rawKey = "language-\(route.cacheKey)"
        case .locale(let action):
            rawKey = "locale-\(action.cacheKey)"
        case .download(let workID, let title, let format):
            rawKey = "download-\(workID)-\(title.ao3CacheKeySafe)-\(format.ao3CacheKeySafe)"
        case .openDoors(let route):
            rawKey = "openDoors-\(route.cacheKey)"
        case .apiV2(let route):
            rawKey = "apiV2-\(route.cacheKey)"
        case .admin(let route):
            rawKey = "admin-\(route.cacheKey)"
        case .admins(let route):
            rawKey = "admins-\(route.cacheKey)"

        case .home:
            rawKey = "home"
        case .unknown:
            rawKey = "unknown"
        case .notAO3:
            rawKey = "notAO3"
        }

        return rawKey.ao3BoundedCacheFileName
    }

    public var relatedEndpoints: [(relation: AO3CacheRelation, endpoint: AO3Endpoint)] {
        let candidates: [(relation: AO3CacheRelation, endpoint: AO3Endpoint)]

        switch self {
        // MARK: Work
        case .work(let id, let route):
            switch route {
            case .main:
                candidates = [
                    (.immediate, .work(id: id, route: .fullWork)),
                    (.secondary, .work(id: id, route: .navigate)),
                    (.secondary, .work(id: id, route: .chapters(.index))),
                ]
            case .fullWork:
                candidates = [
                    (.immediate, .work(id: id, route: .main)),
                    (.secondary, .work(id: id, route: .navigate)),
                    (.secondary, .work(id: id, route: .chapters(.index))),
                ]
            case .edit, .preview, .post, .postDraft, .editTags, .updateTags, .confirmDelete, .removeUserCreatorship:
                candidates = [
                    (.immediate, .work(id: id, route: .main)),
                    (.immediate, .work(id: id, route: .fullWork)),
                    (.secondary, .work(id: id, route: .navigate)),
                    (.indirect, .worksCollection(.index)),
                ]
            case .kudos:
                candidates = [
                    (.immediate, .work(id: id, route: .main)),
                    (.immediate, .work(id: id, route: .fullWork)),
                    (.indirect, .kudos),
                ]
            case .bookmarks:
                candidates = [
                    (.immediate, .work(id: id, route: .bookmarks(.index))),
                    (.secondary, .work(id: id, route: .main)),
                    (.indirect, .bookmarks(.index)),
                ]
            case .comments:
                candidates = [
                    (.immediate, .work(id: id, route: .comments(.index))),
                    (.secondary, .work(id: id, route: .main)),
                    (.secondary, .work(id: id, route: .fullWork)),
                ]
            case .chapter(let cid):
                candidates = [
                    (.immediate, .chapter(id: cid, route: .main)),
                    (.secondary, .work(id: id, route: .main)),
                    (.secondary, .work(id: id, route: .fullWork)),
                ]
            case .chapters(let cRoute):
                var items: [(AO3CacheRelation, AO3Endpoint)] = [
                    (.immediate, .work(id: id, route: .main)),
                    (.immediate, .work(id: id, route: .fullWork)),
                    (.immediate, .work(id: id, route: .navigate)),
                    (.secondary, .work(id: id, route: .chapters(.index))),
                ]
                switch cRoute {
                case .show(let cid), .edit(let cid), .preview(let cid), .post(let cid), .confirmDelete(let cid):
                    items.append((.immediate, .chapter(id: cid, route: .main)))
                case .comments(let cid, _):
                    items.append((.immediate, .chapter(id: cid, route: .comments(.index))))
                    items.append((.secondary, .chapter(id: cid, route: .main)))
                case .index, .new, .manage, .updatePositions:
                    break
                }
                candidates = items
            case .collections, .collectionItems:
                candidates = [
                    (.immediate, .work(id: id, route: .collections(.index))),
                    (.secondary, .work(id: id, route: .main)),
                ]
            case .navigate, .markForLater, .markAsRead, .share, .hitCount, .troubleshooting:
                candidates = [
                    (.secondary, .work(id: id, route: .main)),
                ]
            }

        // MARK: User
        case .user(let username, let route):
            switch route {
            case .dashboard:
                candidates = [
                    (.secondary, .user(username: username, route: .profile)),
                ]
            case .profile, .editProfile, .profilePseuds:
                candidates = [
                    (.immediate, .user(username: username, route: .profile)),
                    (.secondary, .user(username: username, route: .dashboard)),
                ]
            case .changeEmail, .confirmChangeEmail, .changedEmail,
                 .changePassword, .changedPassword,
                 .changeUsername, .changedUsername,
                 .endFirstLogin, .endBanner, .endTosPrompt, .reconfirmEmail:
                candidates = [
                    (.secondary, .user(username: username, route: .profile)),
                    (.secondary, .user(username: username, route: .dashboard)),
                ]
            case .works, .worksSub:
                candidates = [
                    (.immediate, .user(username: username, route: .works)),
                    (.secondary, .user(username: username, route: .dashboard)),
                    (.indirect, .user(username: username, route: .stats)),
                ]
            case .series, .seriesSub:
                candidates = [
                    (.immediate, .user(username: username, route: .series)),
                    (.secondary, .user(username: username, route: .dashboard)),
                ]
            case .bookmarks:
                candidates = [
                    (.immediate, .user(username: username, route: .bookmarks(.index))),
                    (.secondary, .user(username: username, route: .dashboard)),
                    (.indirect, .bookmarks(.index)),
                ]
            case .gifts:
                candidates = [
                    (.secondary, .user(username: username, route: .dashboard)),
                    (.indirect, .gift(.index)),
                ]
            case .subscriptions, .deleteSubscription, .confirmDeleteAllSubscriptions, .deleteAllSubscriptions:
                candidates = [
                    (.immediate, .user(username: username, route: .subscriptions)),
                    (.secondary, .user(username: username, route: .dashboard)),
                ]
            case .allPseuds, .newPseud:
                candidates = [
                    (.immediate, .user(username: username, route: .allPseuds)),
                    (.secondary, .user(username: username, route: .profile)),
                    (.secondary, .user(username: username, route: .dashboard)),
                ]
            case .pseud(let name), .editPseud(let name):
                candidates = [
                    (.immediate, .user(username: username, route: .pseud(name: name))),
                    (.secondary, .user(username: username, route: .allPseuds)),
                    (.secondary, .user(username: username, route: .profile)),
                ]
            case .pseudWorks(let name, _):
                candidates = [
                    (.immediate, .user(username: username, route: .pseudWorks(name: name, action: .index))),
                    (.secondary, .user(username: username, route: .pseud(name: name))),
                    (.secondary, .user(username: username, route: .works)),
                ]
            case .pseudSeries(let name, _):
                candidates = [
                    (.immediate, .user(username: username, route: .pseudSeries(name: name, action: .index))),
                    (.secondary, .user(username: username, route: .pseud(name: name))),
                    (.secondary, .user(username: username, route: .series)),
                ]
            case .pseudBookmarks(let name, _):
                candidates = [
                    (.immediate, .user(username: username, route: .pseudBookmarks(name: name, action: .index))),
                    (.secondary, .user(username: username, route: .pseud(name: name))),
                    (.secondary, .user(username: username, route: .bookmarks(.index))),
                ]
            case .muted, .confirmMute, .muteItem, .confirmUnmute:
                candidates = [
                    (.immediate, .user(username: username, route: .muted)),
                ]
            case .blocked, .confirmBlock, .blockItem, .confirmUnblock:
                candidates = [
                    (.immediate, .user(username: username, route: .blocked)),
                ]
            case .favoriteTags, .deleteFavoriteTag:
                candidates = [
                    (.immediate, .user(username: username, route: .favoriteTags)),
                    (.secondary, .home),
                ]
            case .history(let showToRead):
                candidates = [
                    (.immediate, .user(username: username, route: .history(showToRead: !showToRead))),
                ]
            case .newHistoryItem, .historyItem, .editHistoryItem, .clearHistory, .clearHistoryAction:
                candidates = [
                    (.immediate, .user(username: username, route: .history(showToRead: false))),
                    (.immediate, .user(username: username, route: .history(showToRead: true))),
                ]
            case .inbox, .inboxAction:
                candidates = [
                    (.immediate, .user(username: username, route: .inbox)),
                    (.secondary, .user(username: username, route: .dashboard)),
                ]
            case .skins:
                candidates = [
                    (.secondary, .skin(.index)),
                    (.secondary, .user(username: username, route: .dashboard)),
                ]
            case .collections, .collectionItems:
                candidates = [
                    (.immediate, .user(username: username, route: .collections)),
                    (.secondary, .user(username: username, route: .dashboard)),
                ]
            case .comments:
                candidates = [
                    (.immediate, .user(username: username, route: .comments(.index))),
                    (.secondary, .user(username: username, route: .inbox)),
                ]
            case .stats, .preferences, .tagSets, .nominations, .assignments, .claims, .signups,
                 .creatorships, .relatedWorks, .externalAuthors, .invitations:
                candidates = [
                    (.secondary, .user(username: username, route: .dashboard)),
                ]
            }

        // MARK: Collection
        case .collection(let name, let route):
            switch route {
            case .main:
                candidates = [
                    (.secondary, .collection(name: name, route: .profile)),
                    (.secondary, .collection(name: name, route: .works(.index))),
                ]
            case .edit, .confirmDelete, .profile, .profileAction:
                candidates = [
                    (.immediate, .collection(name: name, route: .main)),
                    (.immediate, .collection(name: name, route: .profile)),
                    (.indirect, .collectionsIndex(.index)),
                ]
            case .works, .bookmarks, .tags, .fandoms, .media, .people, .collections, .gifts, .items:
                candidates = [
                    (.secondary, .collection(name: name, route: .main)),
                    (.indirect, .collectionsIndex(.index)),
                ]
            case .prompts, .participants, .signups, .assignments, .claims, .potentialMatches,
                 .requests, .giftExchange, .promptMeme:
                candidates = [
                    (.secondary, .collection(name: name, route: .main)),
                    (.secondary, .collection(name: name, route: .profile)),
                ]
            }

        // MARK: Tag
        case .tag(let name, let route):
            switch route {
            case .main:
                candidates = [
                    (.secondary, .tag(name: name, route: .works(.index))),
                    (.secondary, .tag(name: name, route: .bookmarks(.index))),
                ]
            case .edit, .massUpdate, .removeAssociation, .wrangle:
                candidates = [
                    (.immediate, .tag(name: name, route: .main)),
                    (.secondary, .tag(name: name, route: .works(.index))),
                    (.secondary, .tag(name: name, route: .bookmarks(.index))),
                    (.indirect, .tagsCollection(.index)),
                ]
            case .feed(let atom):
                candidates = [
                    (.immediate, .tag(name: name, route: .feed(atom: !atom))),
                    (.secondary, .tag(name: name, route: .works(.index))),
                ]
            case .works, .bookmarks, .comments, .troubleshooting:
                candidates = [
                    (.secondary, .tag(name: name, route: .main)),
                ]
            }

        // MARK: Series
        case .series(let id, let route):
            switch route {
            case .main:
                candidates = [
                    (.secondary, .series(id: id, route: .bookmarks(.index))),
                ]
            case .edit, .confirmDelete, .manage, .updatePositions, .removeUserCreatorship:
                candidates = [
                    (.immediate, .series(id: id, route: .main)),
                    (.indirect, .seriesCollection(.index)),
                ]
            case .bookmarks:
                candidates = [
                    (.immediate, .series(id: id, route: .bookmarks(.index))),
                    (.secondary, .series(id: id, route: .main)),
                    (.indirect, .bookmarks(.index)),
                ]
            }

        // MARK: Chapter & Comments
        case .chapter(let id, let route):
            switch route {
            case .main:
                candidates = [
                    (.secondary, .chapter(id: id, route: .comments(.index))),
                ]
            case .edit, .preview, .post, .removeUserCreatorship:
                candidates = [
                    (.immediate, .chapter(id: id, route: .main)),
                ]
            case .comments:
                candidates = [
                    (.immediate, .chapter(id: id, route: .comments(.index))),
                    (.secondary, .chapter(id: id, route: .main)),
                ]
            }

        case .commentThread(let id):
            candidates = [
                (.secondary, .comments(.replies(commentID: id, action: .index))),
            ]

        // MARK: Global Resource Routes
        case .bookmarks(let route):
            switch route {
            case .edit(let id), .confirmDelete(let id), .share(let id), .collectionItems(let id, _):
                candidates = [
                    (.immediate, .bookmarks(.show(id: id))),
                    (.secondary, .bookmarks(.index)),
                ]
            case .show:
                candidates = [(.indirect, .bookmarks(.index))]
            case .index, .new:
                candidates = []
            }

        case .comments(let route):
            switch route {
            case .edit(let id), .approve(let id), .reject(let id), .review(let id),
                 .freeze(let id), .unfreeze(let id), .hide(let id), .unhide(let id),
                 .replies(let id, _):
                candidates = [
                    (.immediate, .commentThread(id: id)),
                ]
            default:
                candidates = []
            }

        case .media(let route):
            switch route {
            case .edit(let id):
                candidates = [
                    (.immediate, .media(.show(id: id))),
                    (.secondary, .media(.index)),
                ]
            case .fandoms(let mid, _):
                candidates = [
                    (.secondary, .media(.show(id: mid))),
                    (.indirect, .media(.index)),
                ]
            case .show:
                candidates = [(.indirect, .media(.index))]
            case .index, .new:
                candidates = []
            }

        case .fandom(let route):
            switch route {
            case .edit(let id), .explicitShow(let id):
                candidates = [
                    (.immediate, .fandom(.show(id: id))),
                    (.secondary, .fandom(.index)),
                ]
            case .show:
                candidates = [(.indirect, .fandom(.index))]
            case .index, .new, .unassigned:
                candidates = []
            }

        case .tagSet(let route):
            switch route {
            case .edit(let id), .batchLoad(let id), .doBatchLoad(let id), .confirmDelete(let id),
                 .nominations(let id, _), .associations(let id, _):
                candidates = [
                    (.immediate, .tagSet(.show(id: id))),
                    (.secondary, .tagSet(.index)),
                ]
            case .show:
                candidates = [(.indirect, .tagSet(.index))]
            case .index, .new, .showOptions:
                candidates = []
            }

        case .externalWork(let route):
            switch route {
            case .edit(let id), .bookmarks(let id, _), .relatedWorks(let id, _):
                candidates = [
                    (.immediate, .externalWork(.show(id: id))),
                    (.secondary, .externalWork(.index)),
                ]
            case .show:
                candidates = [(.indirect, .externalWork(.index))]
            case .index, .new, .fetch:
                candidates = []
            }

        case .externalAuthor(let route):
            switch route {
            case .edit(let id), .names(let id, _):
                candidates = [
                    (.immediate, .externalAuthor(.show(id: id))),
                    (.secondary, .externalAuthor(.index)),
                ]
            case .show:
                candidates = [(.indirect, .externalAuthor(.index))]
            case .index, .new:
                candidates = []
            }

        case .skin(let route):
            switch route {
            case .edit(let id), .preview(let id), .set(let id), .confirmDelete(let id):
                candidates = [
                    (.immediate, .skin(.show(id: id))),
                    (.secondary, .skin(.index)),
                ]
            case .unset:
                candidates = [(.secondary, .skin(.index))]
            case .show:
                candidates = [(.indirect, .skin(.index))]
            case .index, .new:
                candidates = []
            }

        case .news(let id, let route):
            if let id {
                switch route {
                case .edit, .post, .preview:
                    candidates = [
                        (.immediate, .news(id: id, route: .main)),
                        (.secondary, .news(id: nil, route: .main)),
                    ]
                case .comments:
                    candidates = [
                        (.immediate, .news(id: id, route: .comments(.index))),
                        (.secondary, .news(id: id, route: .main)),
                    ]
                case .kudos:
                    candidates = [
                        (.immediate, .news(id: id, route: .main)),
                        (.indirect, .kudos),
                    ]
                case .main, .drafts, .new:
                    candidates = [
                        (.secondary, .news(id: nil, route: .main)),
                    ]
                }
            } else {
                switch route {
                case .drafts, .new:
                    candidates = [(.secondary, .news(id: nil, route: .main))]
                default:
                    candidates = []
                }
            }

        case .faq(let route):
            switch route {
            case .edit(let id), .confirmDelete(let id), .questions(let id, _):
                candidates = [
                    (.immediate, .faq(.show(id: id))),
                    (.secondary, .faq(.index)),
                ]
            case .show:
                candidates = [(.indirect, .faq(.index))]
            case .index, .new, .manage, .updatePositions:
                candidates = []
            }

        case .language(let route):
            switch route {
            case .edit(let id):
                candidates = [
                    (.immediate, .language(.show(id: id))),
                    (.secondary, .language(.index)),
                ]
            case .works(let lid, _), .adminPosts(let lid, _):
                candidates = [
                    (.secondary, .language(.show(id: lid))),
                ]
            case .show:
                candidates = [(.indirect, .language(.index))]
            case .index, .new:
                candidates = []
            }

        case .download(let workID, _, _):
            candidates = [
                (.secondary, .work(id: workID, route: .main)),
            ]

        case .knownIssue(let action):
            if case .edit(let id) = action {
                candidates = [
                    (.immediate, .knownIssue(.show(id: id))),
                    (.secondary, .knownIssue(.index)),
                ]
            } else {
                candidates = []
            }

        case .relatedWork(let action):
            if case .edit(let id) = action {
                candidates = [(.immediate, .relatedWork(.show(id: id)))]
            } else {
                candidates = []
            }

        case .serialWork(let action):
            if case .edit(let id) = action {
                candidates = [(.immediate, .serialWork(.show(id: id)))]
            } else {
                candidates = []
            }

        default:
            candidates = []
        }

        return candidates.filter { $0.endpoint != self }
    }
}

// MARK: - Cache Key Formatting Helpers

internal extension String {
    /// Sanitizes arbitrary path/tag/username strings into injective, readable, cross-platform filesystem-safe key segments.
    /// Spaces (`~20`) and literal tildes (`~7E`) are hex-escaped so distinct inputs never collide.
    var ao3CacheKeySafe: String {
        var result = ""
        result.reserveCapacity(count)
        for scalar in unicodeScalars {
            switch scalar {
            case "a"..."z", "A"..."Z", "0"..."9", "_", "-", ".", "=", "&":
                result.unicodeScalars.append(scalar)
            default:
                let bytes = String(scalar).utf8
                for byte in bytes {
                    let hex = String(byte, radix: 16, uppercase: true)
                    result.append("~")
                    if hex.count == 1 { result.append("0") }
                    result.append(hex)
                }
            }
        }
        // Avoid path-traversal segments like ".." (safe because literal "~" is already escaped to "~7E").
        return result.replacingOccurrences(of: "..", with: "~2E~2E")
    }

    /// Ensures cache keys stay safely within OS filename limits (255 bytes on APFS/ext4) without CryptoKit.
    /// Keeps short keys completely readable; appends a deterministic 64-bit FNV-1a hex suffix only if over 180 bytes.
    var ao3BoundedCacheFileName: String {
        guard utf8.count > 180 else { return self }
        let prefix = String(self.prefix(160))
        return "\(prefix)~h\(self.ao3FNV1a64Hex)"
    }

    /// Produces a disk filename that is both length-bounded and collision-free on case-insensitive filesystems (e.g. APFS).
    /// All-lowercase keys under 180 bytes stay unchanged; keys containing uppercase letters or exceeding 180 bytes
    /// are lowercased and suffixed with `~h<fnv1a64>` computed from the original case-sensitive key.
    var ao3DiskFileName: String {
        let safe = self.ao3CacheKeySafe
        let hasUppercase = safe.unicodeScalars.contains { $0 >= "A" && $0 <= "Z" }
        guard hasUppercase || safe.utf8.count > 180 else { return safe }
        let prefix = String(safe.prefix(160)).lowercased()
        return "\(prefix)~h\(self.ao3FNV1a64Hex)"
    }

    /// Deterministic 64-bit FNV-1a hash (pure Swift, zero external dependencies).
    var ao3FNV1a64: UInt64 {
        var hash: UInt64 = 0xcbf29ce484222325
        for byte in utf8 {
            hash ^= UInt64(byte)
            hash &*= 0x100000001b3
        }
        return hash
    }

    /// Zero-padded 16-character lowercase hex representation of `ao3FNV1a64`.
    var ao3FNV1a64Hex: String {
        let raw = String(self.ao3FNV1a64, radix: 16, uppercase: false)
        if raw.count >= 16 { return raw }
        return String(repeating: "0", count: 16 - raw.count) + raw
    }
}

internal extension Array where Element == URLQueryItem {
    /// Produces a deterministic, order-independent cache key segment for query items.
    var ao3CacheKey: String {
        let sorted = self.sorted { lhs, rhs in
            if lhs.name != rhs.name { return lhs.name < rhs.name }
            return (lhs.value ?? "") < (rhs.value ?? "")
        }
        return sorted.map { item in
            let k = item.name.ao3CacheKeySafe
            if let v = item.value, !v.isEmpty {
                return "\(k)=\(v.ao3CacheKeySafe)"
            }
            return k
        }.joined(separator: "&")
    }
}
