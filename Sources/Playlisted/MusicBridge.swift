//
//  MusicBridge.swift
//  Playlisted
//
//  Talks to the Music app through AppleScript (via /usr/bin/osascript).
//

import AppKit

/// Whether Music is open. AppleScript `tell` would otherwise launch it.
func musicRunning() -> Bool {
    NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.Music").contains { !$0.isTerminated }
}

/// A script that talks to Music, made safe to run in the background: it does nothing unless Music is
/// already running (checked inside the script, right before Music is asked anything). Without this,
/// a scan that started while Music was quitting started Music again. Scripts with handlers can't be
/// wrapped in an `if`; they only run for something the user clicked, with Music open.
func onlyIfMusicRunning(_ script: String) -> String {
    guard script.contains("application \"Music\""), !script.hasPrefix("on "), !script.contains("\non ") else { return script }
    return "if application id \"com.apple.Music\" is running then\n" + script + "\nend if"
}

/// Runs an AppleScript with /usr/bin/osascript. Blocking: call off the main thread.
/// Scripts that talk to Music never start it, unless `launch` (an explicit Play, Show in Music…).
@discardableResult
func osa(_ script: String, launch: Bool = false) -> (out: String, err: String, ok: Bool) {
    var script = script
    if !launch, script.contains("application \"Music\"") {
        guard musicRunning() else { return ("", "Music isn't running", false) }
        script = onlyIfMusicRunning(script)
    }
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

// One line per playlist, "P<TAB>playlist id<TAB>name<TAB>parent folder id<TAB>length in seconds" ("S" instead
// of "P" for a smart playlist; so empty playlists are known too), then one per track in it:
// "T<TAB>playlist id<TAB>track id<TAB>date added to library<TAB>title<TAB>artist<TAB>length in seconds".
// A song's persistent ID is the same in every playlist and in the library.
// Smart playlists are read only when `includeSmart` (an opt-in setting), and only ones without a
// special kind, so not the built-in "Music" playlist that holds the whole library.
func libraryScript(includeSmart: Bool = false) -> String {
    """
tell application "Music"
    set acc to {}
    -- Folders (shown as groups): F, id, parent folder id or "", name.
    set fl to (get every folder playlist)
    set hasFolders to (count of fl) > 0
    repeat with f in fl
        try
            set fp to ""
            try
                set fp to persistent ID of parent of f
            end try
            set end of acc to "F" & tab & (persistent ID of f) & tab & fp & tab & (name of f)
        end try
    end repeat
    repeat with p in (get every user playlist)
        try
            set sm to smart of p
            set ok to (sm is false)
            -- Smart playlists only on request, and only the user's own: built-in ones such as
            -- "Music" (the whole library) have a special kind.
            if sm and \(includeSmart) then set ok to ((special kind of p) as text is "none")
            if ok and (special kind of p) is not folder then
                set pp to persistent ID of p
                set tag to "P"
                if sm then set tag to "S"
                set par to ""
                if hasFolders then
                    try
                        set par to persistent ID of parent of p
                    end try
                end if
                set pd to 0
                try
                    set pd to (duration of p) as integer
                end try
                set end of acc to tag & tab & pp & tab & (name of p) & tab & par & tab & pd
                set ns to name of every track of p
                set ars to artist of every track of p
                set ids to persistent ID of every track of p
                set ds to date added of every track of p
                set durs to {}
                try
                    set durs to duration of every track of p
                end try
                repeat with i from 1 to count of ns
                    set d to ""
                    try
                        set d to (item i of ds) as «class isot» as string
                    end try
                    set du to 0
                    try
                        set du to (item i of durs) as integer
                    end try
                    set end of acc to "T" & tab & pp & tab & (item i of ids) & tab & d & tab & (item i of ns) & tab & (item i of ars) & tab & du
                end repeat
            end if
        end try
    end repeat
end tell
set AppleScript's text item delimiters to linefeed
return acc as text
"""
}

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
    \(findPlaylist(id: playlistID, name: playlistName))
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
            if (count of found) = 0 then
                try
                    set found to (every track of library playlist 1 whose persistent ID is \(asLiteral(id!)))
                end try
            end if
    """
    return """
    tell application "Music"
        with timeout of 10 seconds
            set found to {}
            try
                set found to (every track of library playlist 1 whose name is \(asLiteral(title)) and artist is \(asLiteral(artist)))
            end try
    \(byID)
            if (count of found) = 0 then return "0"
            set fav to false
            try
                set fav to favorited of (item 1 of found)
            end try
            return "1" & tab & fav
        end timeout
    end tell
    """
}

/// "1<TAB>true|false" from `inLibraryScript`: in the library, and favourited?
func parseInLibrary(_ out: String) -> (inLibrary: Bool, favorited: Bool) {
    let f = out.split(separator: "\t")
    return (f.first == "1", f.count > 1 && f[1] == "true")
}

/// Favourites (or un-favourites) the library copies of a song, like ♥ in Music. Returns how many changed.
func favoriteScript(title: String, artist: String, id: String?, on: Bool) -> String {
    let byID = (id ?? "").isEmpty ? "" : """
            if (count of found) = 0 then
                try
                    set found to (every track of library playlist 1 whose persistent ID is \(asLiteral(id!)))
                end try
            end if
    """
    return """
    tell application "Music"
        with timeout of 10 seconds
            set found to {}
            try
                set found to (every track of library playlist 1 whose name is \(asLiteral(title)) and artist is \(asLiteral(artist)))
            end try
    \(byID)
            set n to 0
            repeat with t in found
                -- Only this: favorited and disliked are one setting in Music, and writing
                -- "disliked false" right after "favorited true" cleared the ♥ again.
                set favorited of t to \(on)
                set n to n + 1
            end repeat
            return n
        end timeout
    end tell
    """
}

/// AppleScript lines that set `p` to the user playlist with this persistent ID, else this name
/// (error 9003 if neither exists).
func findPlaylist(id: String, name: String) -> String {
    """
            set p to missing value
            if \(asLiteral(id)) is not "" then
                try
                    set p to (first user playlist whose persistent ID is \(asLiteral(id)))
                end try
            end if
            if p is missing value then
                if not (exists user playlist \(asLiteral(name))) then error "Playlist not found" number 9003
                set p to user playlist \(asLiteral(name))
            end if
    """
}

/// Removes repeated copies of a song from one user playlist, keeping the first. A copy is any entry
/// whose persistent ID is in `trackIDs`. Deletes by position, last first, so positions stay valid
/// (copies of one library track share a persistent ID, so deleting by ID would take them all).
/// Returns how many entries were removed.
func removeExtraCopiesScript(playlistID: String, playlistName: String, trackIDs: [String]) -> String {
    let ids = "{" + trackIDs.map(asLiteral).joined(separator: ", ") + "}"
    return """
    tell application "Music"
        with timeout of 20 seconds
    \(findPlaylist(id: playlistID, name: playlistName))
            set wanted to \(ids)
            set pids to persistent ID of every track of p
            set extra to {}
            set kept to false
            repeat with i from 1 to count of pids
                if wanted contains (item i of pids) then
                    if kept then
                        set end of extra to i
                    else
                        set kept to true
                    end if
                end if
            end repeat
            repeat with k from (count of extra) to 1 by -1
                try
                    delete track (item k of extra) of p
                on error
                    error "Can't edit this playlist" number 9004
                end try
            end repeat
            return (count of extra) as text
        end timeout
    end tell
    """
}
