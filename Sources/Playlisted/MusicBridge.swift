//
//  MusicBridge.swift
//  Playlisted
//
//  Talks to the Music app through AppleScript (via /usr/bin/osascript).
//

import AppKit

/// Whether Music is open. AppleScript `tell` would otherwise launch it.
func musicRunning() -> Bool {
    !NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.Music").isEmpty
}

/// Runs an AppleScript with /usr/bin/osascript. Blocking: call off the main thread.
@discardableResult
func osa(_ script: String) -> (out: String, err: String, ok: Bool) {
    let p = Process()
    p.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
    p.arguments = ["-e", script]
    let o = Pipe(), e = Pipe()
    p.standardOutput = o
    p.standardError = e
    do { try p.run() } catch { return ("", error.localizedDescription, false) }
    // Drain both pipes at once so a full stderr buffer can never stall the script.
    var ed = Data()
    let errRead = DispatchGroup()
    errRead.enter()
    DispatchQueue.global().async {
        ed = e.fileHandleForReading.readDataToEndOfFile()
        errRead.leave()
    }
    let od = o.fileHandleForReading.readDataToEndOfFile()
    errRead.wait()
    p.waitUntilExit()
    let out = String(decoding: od, as: UTF8.self).trimmingCharacters(in: .newlines)
    return (out, String(decoding: ed, as: UTF8.self), p.terminationStatus == 0)
}

/// A Swift string as an AppleScript string literal (quoted and escaped).
func asLiteral(_ s: String) -> String {
    "\"" + s.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"") + "\""
}

// One line per playlist, "P<TAB>playlist id<TAB>name" (so empty playlists are known too), then
// one per track in it: "T<TAB>playlist id<TAB>track id<TAB>date added to library<TAB>title<TAB>artist".
// A song's persistent ID is the same in every playlist and in the library.
let libraryScript = """
tell application "Music"
    set acc to {}
    repeat with p in (get every user playlist)
        try
            if (smart of p) is false and (special kind of p) is not folder then
                set pp to persistent ID of p
                set end of acc to "P" & tab & pp & tab & (name of p)
                set ns to name of every track of p
                set ars to artist of every track of p
                set ids to persistent ID of every track of p
                set ds to date added of every track of p
                repeat with i from 1 to count of ns
                    set d to ""
                    try
                        set d to (item i of ds) as «class isot» as string
                    end try
                    set end of acc to "T" & tab & pp & tab & (item i of ids) & tab & d & tab & (item i of ns) & tab & (item i of ars)
                end repeat
            end if
        end try
    end repeat
end tell
set AppleScript's text item delimiters to linefeed
return acc as text
"""

/// A cheap fingerprint of the playlists (ids, names, total lengths): if it hasn't changed since
/// the last full scan, nothing was added, removed or renamed, and the scan can be skipped.
let playlistsSignatureScript = """
tell application "Music"
    set a to persistent ID of every user playlist
    set b to name of every user playlist
    set c to duration of every user playlist
end tell
set AppleScript's text item delimiters to linefeed
return (a as text) & linefeed & (b as text) & linefeed & (c as text)
"""


/// Adds the current track to a user playlist. Streamed catalog tracks (URL tracks) can't be
/// duplicated straight into a playlist (-10006 "Can only duplicate subscription tracks to library
/// source"), so: try directly → else use the library copy → else add to the library first, then
/// wait for the library copy to appear and add that. `expected` guards against the song changing.
func addCurrentTrackScript(to playlist: String, expected title: String) -> String {
    """
    tell application "Music"
        with timeout of 20 seconds
            if not (exists user playlist \(asLiteral(playlist))) then error "Playlist not found" number 9003
            if (name of current track) is not \(asLiteral(title)) then error "The song changed" number 9001
            set p to user playlist \(asLiteral(playlist))
            set nm to name of current track
            set ar to artist of current track
            -- Already there (e.g. added in Music since the last index): don't add a duplicate.
            if exists (some track of p whose name is nm and artist is ar) then return "already"
            set al to ""
            try
                set al to album of current track
            end try
            try
                duplicate current track to p
                return "ok"
            end try
            set addedToLibrary to false
            repeat 24 times
                set found to (every track of library playlist 1 whose name is nm and artist is ar and album is al)
                if (count of found) = 0 then set found to (every track of library playlist 1 whose name is nm and artist is ar)
                if (count of found) > 0 then
                    try
                        duplicate (item 1 of found) to p
                    on error
                        error "Can't edit this playlist" number 9004
                    end try
                    return "ok"
                end if
                if not addedToLibrary then
                    try
                        duplicate current track to source 1
                    on error
                        error "Couldn't add to your library" number 9002
                    end try
                    set addedToLibrary to true
                end if
                delay 0.25
            end repeat
            error "Couldn't add to your library" number 9002
        end timeout
    end tell
    """
}

/// Removes the given entries (track persistent IDs) from one user playlist; the songs stay in the
/// library and in other playlists. Finds the playlist by persistent ID, else by name. Returns how
/// many entries were removed.
func removeTracksScript(playlistID: String, playlistName: String, trackIDs: [String]) -> String {
    let ids = "{" + trackIDs.map(asLiteral).joined(separator: ", ") + "}"
    return """
    tell application "Music"
        with timeout of 20 seconds
            set p to missing value
            if \(asLiteral(playlistID)) is not "" then
                try
                    set p to (first user playlist whose persistent ID is \(asLiteral(playlistID)))
                end try
            end if
            if p is missing value then
                if not (exists user playlist \(asLiteral(playlistName))) then error "Playlist not found" number 9003
                set p to user playlist \(asLiteral(playlistName))
            end if
            set n to 0
            repeat with tid in \(ids)
                set found to (every track of p whose persistent ID is (contents of tid))
                repeat with t in found
                    try
                        delete t
                        set n to n + 1
                    on error
                        error "Can't edit this playlist" number 9004
                    end try
                end repeat
            end repeat
            return n as text
        end timeout
    end tell
    """
}

/// Whether a song is in the user's library ("1" / "0"): a library track with the same name and
/// artist, or with the playing track's persistent ID (library playback). Read-only; ~0.2 s.
func inLibraryScript(title: String, artist: String, id: String?) -> String {
    let byID = (id ?? "").isEmpty ? "" : """
            if c = 0 then
                try
                    set c to count of (every track of library playlist 1 whose persistent ID is \(asLiteral(id!)))
                end try
            end if
    """
    return """
    tell application "Music"
        with timeout of 10 seconds
            set c to 0
            try
                set c to count of (every track of library playlist 1 whose name is \(asLiteral(title)) and artist is \(asLiteral(artist)))
            end try
    \(byID)
            if c > 0 then return "1"
            return "0"
        end timeout
    end tell
    """
}
