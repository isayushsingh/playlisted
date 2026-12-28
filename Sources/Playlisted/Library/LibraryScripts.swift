//
//  LibraryScripts.swift
//  Playlisted
//
//  AppleScripts for the library tools (Tidy Library window), the broken-song repair, quick play,
//  "Show in Music" and "back to where you were".
//
//  Music's AppleScript can't move a song within a playlist (`move` does nothing), so to put a
//  replacement where the old song was, a playlist is rebuilt from that point: the replacement
//  and copies of every later entry are added to the end first, and only then are the old entries
//  deleted. If anything fails half way, the playlist has extra copies, never missing songs.
//

import Foundation

/// Every library song, one line each:
/// "L<TAB>id<TAB>class<TAB>cloud status<TAB>plays<TAB>last played<TAB>date added<TAB>title<TAB>artist<TAB>album<TAB>album artist
/// <TAB>favourited<TAB>track no<TAB>disc no<TAB>genre<TAB>year<TAB>seconds".
/// Read-only; about a second for 2,000 songs.
let libraryTracksScript = """
tell application "Music"
    set L to library playlist 1
    set ids to persistent ID of every track of L
    set cls to class of every track of L
    set cs to cloud status of every track of L
    set pc to played count of every track of L
    set pd to played date of every track of L
    set da to date added of every track of L
    set nm to name of every track of L
    set ar to artist of every track of L
    set al to album of every track of L
    set aa to album artist of every track of L
    set fv to favorited of every track of L
    set tn to track number of every track of L
    set dn to disc number of every track of L
    set gn to genre of every track of L
    set yr to year of every track of L
    set du to duration of every track of L
    set fids to persistent ID of every file track of L
    set flocs to location of every file track of L
end tell
set acc to {}
repeat with i from 1 to count of fids
    if item i of flocs is not missing value then set end of acc to "D" & tab & (item i of fids)
end repeat
repeat with i from 1 to count of ids
    set p to ""
    try
        set p to (item i of pd) as «class isot» as string
    end try
    set d to ""
    try
        set d to (item i of da) as «class isot» as string
    end try
    set len to 0
    try
        set len to (item i of du) as integer
    end try
    set end of acc to "L" & tab & (item i of ids) & tab & ((item i of cls) as text) & tab & ((item i of cs) as text) & tab & ((item i of pc) as text) & tab & p & tab & d & tab & (item i of nm) & tab & (item i of ar) & tab & (item i of al) & tab & (item i of aa) & tab & ((item i of fv) as text) & tab & ((item i of tn) as text) & tab & ((item i of dn) as text) & tab & (item i of gn) & tab & ((item i of yr) as text) & tab & (len as text)
end repeat
set AppleScript's text item delimiters to linefeed
return acc as text
"""

/// AppleScript list literal of strings.
func asList(_ items: [String]) -> String {
    "{" + items.map(asLiteral).joined(separator: ", ") + "}"
}

/// Handler: in playlist `p`, puts `keepT` where the first entry whose persistent ID is in `olds`
/// was (or nowhere, if the playlist already has it) and drops every entry in `olds`; the order of
/// everything else stays. Music can't move entries, so every later entry is added again at the end
/// and then the old tail is deleted.
/// If Music refuses to add one of them, what was added is taken off again and the simple way is
/// used: `keepT` at the end, the old entries removed (so nothing is lost, only the place).
/// Returns 0 if the playlist had none of `olds`, 1 if it was rebuilt in place, 2 if `keepT` went
/// to the end.
let rebuildHandler = """
on rebuildPlaylist(p, olds, keepT, keepID)
    tell application "Music"
        set pids to persistent ID of every track of p
        set k to 0
        repeat with i from 1 to count of pids
            if olds contains (item i of pids) then
                set k to i
                exit repeat
            end if
        end repeat
        if k = 0 then return 0
        set hadKeep to (pids contains keepID)
        set n0 to count of pids
        set adding to true
        try
            set hasKeep to hadKeep
            repeat with i from k to n0
                if olds contains (item i of pids) then
                    if not hasKeep then
                        duplicate keepT to p
                        set hasKeep to true
                    end if
                else
                    duplicate (track i of p) to p
                end if
            end repeat
            set adding to false
            repeat with i from n0 to k by -1
                delete track i of p
            end repeat
            return 1
        on error errText number errNum
            -- Only the adding can be undone cleanly: the first n0 entries are still untouched.
            if not adding then error errText number errNum
            repeat with i from (count of tracks of p) to (n0 + 1) by -1
                delete track i of p
            end repeat
        end try
        if not hadKeep then duplicate keepT to p
        set pids to persistent ID of every track of p
        repeat with i from (count of pids) to 1 by -1
            if olds contains (item i of pids) then delete track i of p
        end repeat
        return 2
    end tell
end rebuildPlaylist
"""

/// The rebuild over every editable playlist; stops with 9011 (naming the playlist and Music's
/// reason) before anything is deleted from the library if one can't be changed.
private let rebuildAllPlaylists = """
        set nfix to 0
        set nend to 0
        repeat with p in (get every user playlist)
            set ok to false
            try
                set ok to ((smart of p) is false and (special kind of p) is not folder)
            end try
            if ok then
                try
                    set r to my rebuildPlaylist(p, olds, keepT, keepID)
                    if r > 0 then set nfix to nfix + 1
                    if r = 2 then set nend to nend + 1
                on error errText number errNum
                    error "Couldn’t update “" & (name of p) & "”: " & errText & " (" & errNum & ")" number 9011
                end try
            end if
        end repeat
"""

/// Deletes every library track whose ID is in `olds` (which also takes them out of playlists,
/// so this only runs after the playlists were rebuilt).
private let deleteOlds = """
        set gone to 0
        repeat with o in olds
            repeat with t in (every track of library playlist 1 whose persistent ID is (contents of o))
                delete t
                set gone to gone + 1
            end repeat
        end repeat
"""

/// Keeps one copy of a song: puts it in place of the other copies in every playlist, adds their
/// play counts to it (and keeps the latest "last played"), then deletes the other copies.
/// Returns "<playlists updated><TAB><copies deleted><TAB><playlists where it went to the end>".
func keepOneScript(keep: String, others: [String]) -> String {
    """
    \(rebuildHandler)
    tell application "Music"
        with timeout of 600 seconds
            set keepID to \(asLiteral(keep))
            set olds to \(asList(others))
            set found to (every track of library playlist 1 whose persistent ID is keepID)
            if (count of found) = 0 then error "The copy to keep is gone" number 9010
            set keepT to item 1 of found
    \(rebuildAllPlaylists)
            set total to played count of keepT
            set latest to played date of keepT
            repeat with o in olds
                repeat with t in (every track of library playlist 1 whose persistent ID is (contents of o))
                    set total to total + (played count of t)
                    set d to played date of t
                    if d is not missing value then
                        if latest is missing value then
                            set latest to d
                        else if d > latest then
                            set latest to d
                        end if
                    end if
                end repeat
            end repeat
            set played count of keepT to total
            if latest is not missing value then set played date of keepT to latest
    \(deleteOlds)
            return (nfix as text) & tab & (gone as text) & tab & (nend as text)
        end timeout
    end tell
    """
}

/// Replaces library copies that won't play (`broken`) with the version that's playing now:
/// uses a working library copy if there is one, else adds the playing song to the library, then
/// swaps it into every playlist in the same place and deletes the broken copies.
/// Returns "<playlists updated><TAB><copies deleted><TAB><playlists where it went to the end>".
func replaceBrokenScript(expected title: String, broken: [String]) -> String {
    """
    \(rebuildHandler)
    tell application "Music"
        with timeout of 600 seconds
            if (name of current track) is not \(asLiteral(title)) then error "The song changed" number 9001
            set nm to name of current track
            set ar to artist of current track
            set olds to \(asList(broken))
            set b0 to persistent ID of (every track of library playlist 1 whose name is nm and artist is ar)
            set keepT to missing value
            repeat with t in (every track of library playlist 1 whose name is nm and artist is ar)
                if olds does not contain (persistent ID of t) then
                    set s to (cloud status of t) as text
                    if s is not "no longer available" and s is not "error" then set keepT to contents of t
                end if
            end repeat
            if keepT is missing value then
                try
                    duplicate current track to source 1
                on error
                    error "Couldn't add to your library" number 9002
                end try
                repeat 24 times
                    delay 0.25
                    repeat with t in (every track of library playlist 1 whose name is nm and artist is ar)
                        if b0 does not contain (persistent ID of t) then set keepT to contents of t
                    end repeat
                    if keepT is not missing value then exit repeat
                end repeat
            end if
            if keepT is missing value then error "Music didn't add a working copy" number 9012
            set keepID to persistent ID of keepT
    \(rebuildAllPlaylists)
    \(deleteOlds)
            return (nfix as text) & tab & (gone as text) & tab & (nend as text)
        end timeout
    end tell
    """
}

/// Sets the album name of the given library songs (to put a split album back together).
func mergeAlbumScript(trackIDs: [String], album: String) -> String {
    """
    tell application "Music"
        with timeout of 120 seconds
            set n to 0
            repeat with x in \(asList(trackIDs))
                repeat with t in (every track of library playlist 1 whose persistent ID is (contents of x))
                    set album of t to \(asLiteral(album))
                    set n to n + 1
                end repeat
            end repeat
            return n as text
        end timeout
    end tell
    """
}

/// Starts one of the user's playlists from the top.
func playPlaylistScript(_ name: String) -> String {
    "tell application \"Music\"\nplay user playlist \(asLiteral(name))\nend tell"
}

/// Plays a library song by title and artist; "none" if the library doesn't have it.
func playLibrarySongScript(title: String, artist: String) -> String {
    """
    tell application "Music"
        set found to (every track of library playlist 1 whose name is \(asLiteral(title)) and artist is \(asLiteral(artist)))
        if (count of found) = 0 then return "none"
        play (item 1 of found)
        return "ok"
    end tell
    """
}

/// Brings Music forward with the playing song selected and scrolled into view.
let revealCurrentScript = """
tell application "Music"
    activate
    try
        reveal current track
    end try
end tell
"""

/// Where the playing song is playing from:
/// "<playlist id><TAB><playlist name><TAB><class><TAB><songs in it><TAB><index of the song><TAB><song title>".
/// Empty fields when Music doesn't say (e.g. an album from search).
let playContextScript = """
tell application "Music"
    if player state is stopped then return ""
    set out to tab & tab & tab
    try
        set cp to current playlist
        set out to (persistent ID of cp) & tab & (name of cp) & tab & ((class of cp) as text) & tab & ((count of tracks of cp) as text)
    end try
    set ix to ""
    try
        set ix to (index of current track) as text
    end try
    set nm to ""
    try
        set nm to name of current track
    end try
    return out & tab & ix & tab & nm
end tell
"""

/// Starts playlist `id` again at song number `index` (or the first song named `title` if the
/// playlist changed since).
func resumeScript(playlistID: String, index: Int, title: String) -> String {
    """
    tell application "Music"
        set p to (first playlist whose persistent ID is \(asLiteral(playlistID)))
        set t to missing value
        try
            if name of track \(index) of p is \(asLiteral(title)) then set t to track \(index) of p
        end try
        if t is missing value then
            set found to (every track of p whose name is \(asLiteral(title)))
            if (count of found) > 0 then set t to item 1 of found
        end if
        if t is missing value then set t to track \(max(1, index)) of p
        play t
    end tell
    """
}

/// Adds a library song to a playlist (the window's Artists and History sections); "already" if
/// the playlist has it. 9010 = the song left the library, 9003 = no such playlist.
func addLibraryTrackScript(trackID: String, playlist: String) -> String {
    """
    tell application "Music"
        set found to (every track of library playlist 1 whose persistent ID is \(asLiteral(trackID)))
        if (count of found) = 0 then error "gone" number 9010
        set ps to (every user playlist whose name is \(asLiteral(playlist)) and smart is false)
        if (count of ps) = 0 then error "no playlist" number 9003
        set p to item 1 of ps
        if (count of (every track of p whose persistent ID is \(asLiteral(trackID)))) > 0 then return "already"
        duplicate (item 1 of found) to p
        return "ok"
    end tell
    """
}

/// Brings Music forward with a library song selected.
func revealTrackScript(trackID: String) -> String {
    """
    tell application "Music"
        set found to (every track of library playlist 1 whose persistent ID is \(asLiteral(trackID)))
        if (count of found) = 0 then error "gone" number 9010
        activate
        reveal (item 1 of found)
    end tell
    """
}
