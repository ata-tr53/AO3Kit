//
//  AO3ImageStore.swift
//  AO3Kit
//
//  Created by İsmail Ata Bayraktutan on 11.11.2026.
//

import Foundation

public actor AO3ImageStore {
    
    private final class MemoryEntry: NSObject {
        let data: Data
        init(data: Data) { self.data = data }
    }
    
    private struct StoreMetadata: Codable, Equatable {
        let isEncrypted: Bool
        let encryptionVersion: String?
    }
    
    private static let metadataFileName = "AO3ImageStore_Meta.json"
    
    private let fileManager = FileManager.default
    private let diskCacheURL: URL
    private var metadataURL: URL { diskCacheURL.appendingPathComponent(Self.metadataFileName) }
    private let memoryCache = NSCache<NSString, MemoryEntry>()
    
    public let storageStrategy: AO3CacheStrategy
    public let diskByteLimit: Int
    public let fileProtection: AO3FileProtection
    public let encryption: AO3CacheEncryptionConfig
    
    private var usesMemory: Bool { storageStrategy.usesMemory }
    private var usesDisk: Bool { storageStrategy.usesDisk }
    
    public init(
        diskDirectoryName: String = "AO3KitImageCache",
        baseDirectoryURL: URL? = nil,
        storageStrategy: AO3CacheStrategy = .both,
        memoryCountLimit: Int = 50,
        diskByteLimit: Int = 100 * 1024 * 1024, // 100 MB default for images
        fileProtection: AO3FileProtection = .completeUntilFirstUserAuthentication,
        encryption: AO3CacheEncryptionConfig = .none
    ) {
        self.storageStrategy = storageStrategy
        self.diskByteLimit = diskByteLimit
        self.fileProtection = fileProtection
        self.encryption = encryption
        self.memoryCache.countLimit = memoryCountLimit
        
        let fallbackDir = fileManager.temporaryDirectory
        let defaultBaseDir = fileManager.urls(for: .cachesDirectory, in: .userDomainMask).first
            ?? fallbackDir
        let baseCacheDir = baseDirectoryURL ?? defaultBaseDir
        let cacheDir = baseCacheDir.appendingPathComponent(diskDirectoryName)
        self.diskCacheURL = cacheDir
        
        if storageStrategy.usesDisk {
            AO3DiskHardening.ensurePrivateDirectory(at: cacheDir, fileManager: fileManager)
            let currentMeta = StoreMetadata(isEncrypted: encryption.isDataEncrypted, encryptionVersion: encryption.version)
            let metaURL = cacheDir.appendingPathComponent(Self.metadataFileName)
            let shouldSweepExisting: Bool
            if let data = try? Data(contentsOf: metaURL),
               let savedMeta = try? JSONDecoder().decode(StoreMetadata.self, from: data) {
                shouldSweepExisting = (savedMeta != currentMeta)
            } else {
                shouldSweepExisting = currentMeta.isEncrypted || currentMeta.encryptionVersion != nil
            }
            if shouldSweepExisting {
                try? fileManager.removeItem(at: cacheDir)
                AO3DiskHardening.ensurePrivateDirectory(at: cacheDir, fileManager: fileManager)
            }
            if let encoded = try? JSONEncoder().encode(currentMeta) {
                AO3DiskHardening.writePrivateFile(encoded, to: metaURL, protection: fileProtection, fileManager: fileManager)
            }
        }
    }
    
    // MARK: - Read
    
    public func data(forKey key: String) -> Data? {
        let nsKey = NSString(string: key)
        
        // 1. Check RAM
        if usesMemory, let memEntry = memoryCache.object(forKey: nsKey) {
            return memEntry.data
        }
        
        // 2. Check Disk
        if usesDisk {
            var fileURL = diskCacheURL.appendingPathComponent(safeFileName(for: key))
            if let rawDiskData = try? Data(contentsOf: fileURL) {
                let diskData: Data
                if let decryptData = encryption.decryptData {
                    guard let decrypted = try? decryptData(rawDiskData) else {
                        try? fileManager.removeItem(at: fileURL)
                        return nil
                    }
                    diskData = decrypted
                } else {
                    diskData = rawDiskData
                }
                
                // Populate RAM for subsequent reads
                if usesMemory {
                    memoryCache.setObject(MemoryEntry(data: diskData), forKey: nsKey)
                }
                
                // Update access timestamp for LRU tracking
                var resourceValues = URLResourceValues()
                resourceValues.contentAccessDate = Date()
                try? fileURL.setResourceValues(resourceValues)
                
                return diskData
            }
        }
        
        return nil
    }
    
    // MARK: - Write
    
    public func store(_ data: Data, forKey key: String) {
        let nsKey = NSString(string: key)
        
        if usesMemory {
            memoryCache.setObject(MemoryEntry(data: data), forKey: nsKey)
        }
        
        if usesDisk {
            let dataToWrite: Data
            if let encryptData = encryption.encryptData {
                guard let encrypted = try? encryptData(data) else { return }
                dataToWrite = encrypted
            } else {
                dataToWrite = data
            }
            let fileURL = diskCacheURL.appendingPathComponent(safeFileName(for: key))
            AO3DiskHardening.writePrivateFile(dataToWrite, to: fileURL, protection: fileProtection, fileManager: fileManager)
            enforceDiskLimit()
        }
    }
    
    // MARK: - Deletion & Eviction
    
    public func delete(forKey key: String) {
        memoryCache.removeObject(forKey: NSString(string: key))
        if usesDisk {
            let fileURL = diskCacheURL.appendingPathComponent(safeFileName(for: key))
            try? fileManager.removeItem(at: fileURL)
        }
    }
    
    public func clearAll() {
        memoryCache.removeAllObjects()
        if usesDisk {
            try? fileManager.removeItem(at: diskCacheURL)
            AO3DiskHardening.ensurePrivateDirectory(at: diskCacheURL, fileManager: fileManager)
            let currentMeta = StoreMetadata(isEncrypted: encryption.isDataEncrypted, encryptionVersion: encryption.version)
            if let encoded = try? JSONEncoder().encode(currentMeta) {
                AO3DiskHardening.writePrivateFile(encoded, to: metadataURL, protection: fileProtection, fileManager: fileManager)
            }
        }
    }
    
    /// Trims the disk cache down to `diskByteLimit` by evicting the Least Recently Used (LRU) image files.
    private func enforceDiskLimit() {
        guard usesDisk, diskByteLimit > 0 else { return }
        
        let keys: [URLResourceKey] = [.fileSizeKey, .contentAccessDateKey]
        guard let fileURLs = try? fileManager.contentsOfDirectory(at: diskCacheURL, includingPropertiesForKeys: keys) else { return }
        
        var totalSize = 0
        var cacheFiles: [(url: URL, size: Int, accessDate: Date)] = []
        
        for url in fileURLs where url.lastPathComponent != Self.metadataFileName {
            if let resources = try? url.resourceValues(forKeys: Set(keys)),
               let size = resources.fileSize,
               let accessDate = resources.contentAccessDate {
                totalSize += size
                cacheFiles.append((url: url, size: size, accessDate: accessDate))
            }
        }
        
        guard totalSize > diskByteLimit else { return }
        
        cacheFiles.sort { $0.accessDate < $1.accessDate }
        
        for file in cacheFiles {
            try? fileManager.removeItem(at: file.url)
            totalSize -= file.size
            if totalSize <= diskByteLimit { break }
        }
    }
    
    private func safeFileName(for key: String) -> String {
        let base = encryption.obfuscateFileName?(key) ?? key
        return base.ao3DiskFileName
    }
}
