//
//  CompanionScripts.swift
//  Playlisted
//
//  AppleScript for the 1.11 window features: the artists-apart shuffle playlist, adding songs one
//  playlist is missing, finding a moved file, editing details, and covers for your own files.
//

import Foundation

/// The playlist Playlisted makes for "Shuffle, artists apart". Rewritten each time, left out of the index.
let spreadShuffleName = "Shuffled by Playlisted"
let spreadShuffleNote = "Made by Playlisted: shuffled with the same artist kept apart. Replaced each time you shuffle this way."

/// Playlists Playlisted makes for itself: never shown, never matched.
let helperPlaylistNames: Set<String> = [albumShuffleName, spreadShuffleName]

/// (Re)makes one of Playlisted's own playlists with these library songs in this order (the old one
/// is deleted only if its description is `note`, so a playlist of yours with the same name is never
/// touched), then plays it with Shuffle off so the order holds. Returns how many songs went in.
func helperPlaylistScript(trackIDs: [String], name: String, note: String, play: Bool = true) -> String {
    """
    tell application "Music"
        with timeout of 300 seconds
            set L to library playlist 1
            repeat with x in (get every user playlist whose name is \(asLiteral(name)))
                if description of x is \(asLiteral(note)) then delete x
            end repeat
            set p to make new user playlist with properties {name:\(asLiteral(name)), description:\(asLiteral(note))}
            repeat with i in \(asList(trackIDs))
                try
                    duplicate (first track of L whose persistent ID is (contents of i)) to p
                end try
            end repeat
            set n to count of tracks of p
            if n > 0 and \(play) then
                set shuffle enabled to false
                play p
            end if
            return n as text
        end timeout
    end tell
    """
}

/// Adds library songs to a playlist, skipping ones it already has. 9003 = no such playlist.
/// Returns "<added><TAB><skipped>".
func addTracksScript(trackIDs: [String], playlistID: String, playlistName: String) -> String {
    """
    tell application "Music"
        with timeout of 300 seconds
    \(findPlaylist(id: playlistID, name: playlistName))
            set have to persistent ID of every track of p
            set added to 0
            set skipped to 0
            repeat with x in \(asList(trackIDs))
                if have contains (contents of x) then
                    set skipped to skipped + 1
                else
                    try
                        duplicate (first track of library playlist 1 whose persistent ID is (contents of x)) to p
                        set added to added + 1
                    on error
                        set skipped to skipped + 1
                    end try
                end if
            end repeat
            return (added as text) & tab & (skipped as text)
        end timeout
    end tell
    """
}

/// Points one of your own songs at a file again (after it was moved or renamed). 9010 = the song
/// isn't in the library any more.
func relinkScript(trackID: String, path: String) -> String {
    """
    set f to (POSIX file \(asLiteral(path)))
    tell application "Music"
        set found to (every file track of library playlist 1 whose persistent ID is \(asLiteral(trackID)))
        if (count of found) = 0 then error "gone" number 9010
        set location of (item 1 of found) to f
        return "ok"
    end tell
    """
}

/// Writes new details to library songs (Music updates every playlist with them).
/// Returns how many songs were changed.
func editTracksScript(_ edits: [TrackChanges]) -> String {
    let body = edits.map { e -> String in
        let sets = e.changes.map { c -> String in
            let value = c.field == .year ? String(Int(c.value) ?? 0) : asLiteral(c.value)
            return "                    set \(c.field.property) of t to \(value)"
        }.joined(separator: "\n")
        return """
                repeat with t in (every track of library playlist 1 whose persistent ID is \(asLiteral(e.id)))
        \(sets)
                    set n to n + 1
                end repeat
        """
    }.joined(separator: "\n")
    return """
    tell application "Music"
        with timeout of 300 seconds
            set n to 0
    \(body)
            return n as text
        end timeout
    end tell
    """
}

/// Persistent IDs of your own files that have no cover, one per line. Only files: Apple Music's
/// covers come from Apple. Read-only.
let missingArtworkScript = """
tell application "Music"
    set out to {}
    repeat with t in (get every file track of library playlist 1)
        try
            if (count of artworks of t) = 0 then set end of out to persistent ID of t
        end try
    end repeat
end tell
set AppleScript's text item delimiters to linefeed
return out as text
"""

/// Puts a JPEG on one of your own songs as its cover.
func setArtworkScript(trackID: String, path: String) -> String {
    """
    set img to read (POSIX file \(asLiteral(path))) as JPEG picture
    tell application "Music"
        set found to (every track of library playlist 1 whose persistent ID is \(asLiteral(trackID)))
        if (count of found) = 0 then error "gone" number 9010
        set data of artwork 1 of (item 1 of found) to img
        return "ok"
    end tell
    """
}
