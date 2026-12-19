//
//  LibraryLogic.swift
//  Playlisted
//
//  The library tools' logic, without Music or UI: parsing the library scan, finding several
//  copies of one song, albums split across editions, and songs that won't play.
//

import Foundation

/// One song in the library.
struct LibTrack: Equatable, Identifiable {
    let id: String          // persistent ID
    let cls: String         // AppleScript class: "file track", "shared track", "URL track"
    let cloud: String       // cloud status as text: "subscription", "matched", "no longer available", …
    let plays: Int
    let lastPlayed: Date?
    let added: Date?
    let title: String
    let artist: String
    let album: String
    let albumArtist: String
    let tkey: String
    let akeys: Set<String>

    /// Greyed out in Music: Apple no longer streams this copy. "error" counts too, except for
    /// your own files (an upload error doesn't stop a local file from playing).
    var broken: Bool { cloud == "no longer available" || (cloud == "error" && cls != "file track") }

    /// From a single or an EP ("Song - Single", "Name - EP"), as Apple names them.
    var isSingle: Bool { album.hasSuffix(" - Single") || album.hasSuffix(" - EP") }
}

/// Parses `libraryTracksScript` output.
func parseLibrary(_ out: String) -> [LibTrack] {
    out.split(separator: "\n", omittingEmptySubsequences: true).compactMap { line in
        let f = line.split(separator: "\t", maxSplits: 10, omittingEmptySubsequences: false).map(String.init)
        guard f.count == 11, f[0] == "L" else { return nil }
        return LibTrack(id: f[1], cls: f[2], cloud: f[3], plays: Int(f[4]) ?? 0,
                        lastPlayed: parseLocalISO(f[5]), added: parseLocalISO(f[6]),
                        title: f[7], artist: f[8], album: f[9], albumArtist: f[10],
                        tkey: titleKey(f[7]), akeys: artistKeys(f[8]))
    }
}

/// Whether two songs count as the same song: same normalised title (so "feat." and "Remastered"
/// don't matter, "Live" and "Acoustic" do) and at least one artist in common.
func sameSong(_ a: LibTrack, _ b: LibTrack) -> Bool {
    a.tkey == b.tkey && !a.tkey.isEmpty
        && (a.akeys.isEmpty || b.akeys.isEmpty || !a.akeys.isDisjoint(with: b.akeys))
}

// MARK: Several copies of one song

struct DupGroup: Identifiable, Equatable {
    /// Copies, the suggested one to keep first.
    let tracks: [LibTrack]
    var id: String { tracks.map(\.id).sorted().joined(separator: ",") }
    var suggested: LibTrack { tracks[0] }
    /// A single or EP copy of a song that's also on a proper album.
    var singleOnAlbum: Bool { tracks.contains(where: \.isSingle) && tracks.contains { !$0.isSingle } }
}

/// Groups of two or more library copies of the same song. Copies are ordered best to keep first:
/// one that plays, then the one in most playlists, then an album copy over a single or EP, then
/// the most played, then the oldest.
func duplicateGroups(_ tracks: [LibTrack], playlistCount: (String) -> Int) -> [DupGroup] {
    var groups: [DupGroup] = []
    for (key, same) in Dictionary(grouping: tracks, by: \.tkey) where !key.isEmpty && same.count > 1 {
        // Cluster by shared artists (the same title by different artists isn't a copy).
        var clusters: [[LibTrack]] = []
        for t in same {
            if let i = clusters.firstIndex(where: { $0.contains { sameSong($0, t) } }) {
                clusters[i].append(t)
            } else {
                clusters.append([t])
            }
        }
        for c in clusters where c.count > 1 {
            groups.append(DupGroup(tracks: c.sorted { better($0, than: $1, playlistCount) }))
        }
    }
    return groups.sorted {
        $0.suggested.title.localizedStandardCompare($1.suggested.title) == .orderedAscending
    }
}

private func better(_ a: LibTrack, than b: LibTrack, _ playlistCount: (String) -> Int) -> Bool {
    if a.broken != b.broken { return !a.broken }
    let pa = playlistCount(a.id), pb = playlistCount(b.id)
    if pa != pb { return pa > pb }
    if a.isSingle != b.isSingle { return !a.isSingle }
    if a.plays != b.plays { return a.plays > b.plays }
    return (a.added ?? .distantFuture) < (b.added ?? .distantFuture)
}

// MARK: Albums split across editions

/// Words that mark another edition of the same album.
private let editionWords = ["deluxe", "expanded", "remaster", "anniversary", "edition", "bonus",
                            "special", "extended", "complete", "platinum", "super", "collector"]

/// The album name without edition notes: "Name (Deluxe Edition)", "Name [Remastered 2011]" and
/// "Name - Expanded Edition" all become "name". Other brackets (a film's soundtrack, "Live")
/// stay, so different albums don't merge.
func albumBase(_ album: String) -> String {
    var s = fold(album)
    func isEdition(_ part: String) -> Bool { editionWords.contains { part.contains($0) } }
    // Bracketed notes.
    for (open, close) in [("(", ")"), ("[", "]")] {
        while let o = s.range(of: open, options: .backwards),
              let c = s.range(of: close, range: o.upperBound..<s.endIndex) {
            let inner = String(s[o.upperBound..<c.lowerBound])
            guard isEdition(inner) else { break }
            s.removeSubrange(o.lowerBound..<c.upperBound)
        }
    }
    // " - Deluxe Edition" style suffix.
    if let dash = s.range(of: " - ", options: .backwards), isEdition(String(s[dash.upperBound...])) {
        s = String(s[..<dash.lowerBound])
    }
    return s.trimmingCharacters(in: .whitespaces)
}

struct SplitAlbum: Identifiable, Equatable {
    struct Part: Equatable { let album: String; let tracks: [LibTrack] }
    let artist: String
    /// Largest part first: its name is the one to merge into.
    let parts: [Part]
    var id: String { artist + "|" + parts.map(\.album).joined(separator: "|") }
    var target: String { parts[0].album }
    /// Songs whose album name changes when merging.
    var toMove: [LibTrack] { parts.dropFirst().flatMap(\.tracks) }
}

/// Albums whose songs ended up under two or more editions of the same name (same album artist).
/// Singles and EPs are left out: a single that's also on the album is a copy, not a split.
func splitAlbums(_ tracks: [LibTrack]) -> [SplitAlbum] {
    let albums = tracks.filter { !$0.isSingle && !$0.album.isEmpty }
    let byKey = Dictionary(grouping: albums) { t -> String in
        let who = t.albumArtist.isEmpty ? t.artist : t.albumArtist
        return fold(who) + "|" + albumBase(t.album)
    }
    var out: [SplitAlbum] = []
    for (_, ts) in byKey {
        let names = Dictionary(grouping: ts, by: \.album)
        guard names.count > 1 else { continue }
        let parts = names.map { SplitAlbum.Part(album: $0.key, tracks: $0.value) }
            .sorted { $0.tracks.count != $1.tracks.count ? $0.tracks.count > $1.tracks.count : $0.album < $1.album }
        let who = ts[0].albumArtist.isEmpty ? ts[0].artist : ts[0].albumArtist
        out.append(SplitAlbum(artist: who, parts: parts))
    }
    return out.sorted { $0.target.localizedStandardCompare($1.target) == .orderedAscending }
}

// MARK: Pinned playlists

/// `names` with the pinned ones first, in pin order (pins missing from `names` are skipped).
func pinFirst(_ names: [String], pins: [String]) -> [String] {
    let have = Set(names)
    let top = pins.filter { have.contains($0) }
    let topSet = Set(top)
    return top + names.filter { !topSet.contains($0) }
}
