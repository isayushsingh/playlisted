//
//  MoreScripts.swift
//  Playlisted
//
//  AppleScript for groups (Music's playlist folders), shuffle by album and playing a group.
//  Verified on throwaway playlists: `move` puts a playlist into a folder (or from one folder into
//  another) and keeps its persistent ID; moving it back to the top level runs but does nothing,
//  so taking a playlist out of a group is done by dragging in Music.
//

import Foundation

/// Name and description of the one playlist Playlisted makes for shuffle by album. It's
/// rewritten each time and left out of the index.
let albumShuffleName = "Shuffled by Album"
let albumShuffleNote = "Made by Playlisted: whole albums in random order. Replaced each time you shuffle by album."

/// Creates a group (folder) named `name` and moves the playlist with persistent ID `playlistID`
/// into it. Returns the new folder's ID.
func newGroupScript(name: String, playlistID: String) -> String {
    """
    tell application "Music"
        set p to (first user playlist whose persistent ID is \(asLiteral(playlistID)))
        set f to make new folder playlist with properties {name:\(asLiteral(name))}
        move p to f
        return persistent ID of f
    end tell
    """
}

/// Moves a playlist into a group (folder), both by persistent ID.
func moveToGroupScript(playlistID: String, folderID: String) -> String {
    """
    tell application "Music"
        set p to (first user playlist whose persistent ID is \(asLiteral(playlistID)))
        set f to (first folder playlist whose persistent ID is \(asLiteral(folderID)))
        move p to f
        return "ok"
    end tell
    """
}

/// Plays every song in a group (Music plays a folder as one long playlist), shuffled or in order.
func playGroupScript(folderID: String, shuffle: Bool) -> String {
    """
    tell application "Music"
        set f to (first folder playlist whose persistent ID is \(asLiteral(folderID)))
        set shuffle enabled to \(shuffle)
        play f
        return "ok"
    end tell
    """
}

/// Shows a playlist or group in Music.
func revealPlaylistScript(id: String) -> String {
    """
    tell application "Music"
        activate
        reveal (first playlist whose persistent ID is \(asLiteral(id)))
    end tell
    """
}

/// (Re)makes the shuffle-by-album playlist with these library songs in this order, then plays it
/// with Shuffle off (so the order holds). Returns how many songs went in.
func albumShuffleScript(trackIDs: [String], name: String = albumShuffleName, play: Bool = true) -> String {
    """
    tell application "Music"
        with timeout of 300 seconds
            set L to library playlist 1
            repeat with x in (get every user playlist whose name is \(asLiteral(name)))
                if description of x is \(asLiteral(albumShuffleNote)) then delete x
            end repeat
            set p to make new user playlist with properties {name:\(asLiteral(name)), description:\(asLiteral(albumShuffleNote))}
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
