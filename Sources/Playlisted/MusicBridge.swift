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

// One line per playlist: "playlist" (no tab, so empty playlists are known too),
// then one line per (playlist, track): "playlist<TAB>title<TAB>artist"
let libraryScript = """
tell application "Music"
    set acc to {}
    repeat with p in (get every user playlist)
        try
            if (smart of p) is false and (special kind of p) is not folder then
                set pn to name of p
                set end of acc to pn
                set ns to name of every track of p
                set ars to artist of every track of p
                repeat with i from 1 to count of ns
                    set end of acc to pn & tab & (item i of ns) & tab & (item i of ars)
                end repeat
            end if
        end try
    end repeat
end tell
set AppleScript's text item delimiters to linefeed
return acc as text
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
