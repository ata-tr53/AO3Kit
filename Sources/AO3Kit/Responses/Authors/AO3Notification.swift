//
//  AO3Notification.swift
//  AO3Kit
//
//  Created by İsmail Ata Bayraktutan on 3.10.2026.
//

import Foundation

public struct AO3Notification: Identifiable, Sendable, Codable, Hashable, AO3Response, AO3IconPresentable {
    public let id: Int
    
    public var user: AO3CommenterType
    public var commentLocation: AO3CommentLink
    
    public var relativeDate: String
    public var contentHTML: String
    
    public var isRead: Bool
    public var isRepliedTo: Bool
    
    public static var responseType: ResponseType { return .inboxNotification }
    public var icon: AO3Image? { return user.displayIcon }
    
    public init(
        id: Int,
        user: AO3CommenterType,
        commentLocation: AO3CommentLink,
        relativeDate: String,
        contentHTML: String,
        isRead: Bool,
        isRepliedTo: Bool
    ) {
        self.id = id
        self.user = user
        self.commentLocation = commentLocation
        self.relativeDate = relativeDate
        self.contentHTML = contentHTML
        self.isRead = isRead
        self.isRepliedTo = isRepliedTo
    }
}
