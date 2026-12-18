# playback-source-fallback Specification

## Purpose

Keeps an episode playing when its source can't serve it, by finding the same episode on another enabled source and continuing there without the user searching again.

## Requirements

### Requirement: Fall back after the source's own retries
The player SHALL look for the episode on other sources only after its source's own recovery is used up. Before the first frame, that means every offered quality failed, or the quality lookup itself failed. Mid-episode, it means the reconnect attempts failed.

#### Scenario: All qualities fail before playback starts
- **WHEN** an episode's source offers 1080p and 720p and both fail to play
- **THEN** the player looks for the same episode on another enabled source instead of showing the error card

#### Scenario: A quality still untried
- **WHEN** 1080p fails and 720p hasn't been tried yet
- **THEN** the player tries 720p on the same source first and doesn't start a fallback lookup

#### Scenario: Reconnects run out mid-episode
- **WHEN** an episode has been playing and the stream drops, and both reconnect attempts fail
- **THEN** the player looks for the same episode on another enabled source

### Requirement: Same show only
A candidate from another source SHALL be used only when it resolves to the same AniList entry as the show being played. Where the user has manually linked a source page to an AniList entry, that link SHALL decide the match.

#### Scenario: Same AniList entry
- **WHEN** another source lists a series whose AniList entry is the one being played
- **THEN** that series is eligible for fallback

#### Scenario: Similar title, different entry
- **WHEN** another source's search returns "Title Season 2" while season 1 is playing, and it resolves to a different AniList entry
- **THEN** the player doesn't use it

#### Scenario: Manual link wins
- **WHEN** the user has linked a source page to AniList entry 123 and the show being played is entry 123
- **THEN** that page is eligible, whatever automatic matching would say

### Requirement: Eligible shows and sources
Fallback SHALL only run for a streamed show with a known AniList id. It SHALL only use enabled sources other than the ones already tried for that episode, and SHALL skip sources whose search is paused after repeated failures.

#### Scenario: No AniList id
- **WHEN** an episode fails for a show with no AniList id
- **THEN** the player shows the error card without a fallback lookup

#### Scenario: Local or downloaded file
- **WHEN** a file from a local folder, a LAN-shared folder or a download fails to play
- **THEN** the player shows the error card without a fallback lookup

#### Scenario: Disabled source
- **WHEN** a source carrying the show is disabled in Settings
- **THEN** fallback never uses it

### Requirement: Same episode on the new source
The player SHALL play the episode with the same number on the fallback source. If the two sources number the show's episodes from different starting points, the player SHALL shift the number by that difference. A source without the episode SHALL be passed over.

#### Scenario: Matching number
- **WHEN** episode 5 fails and the fallback source lists episode 5
- **THEN** the player plays episode 5 from the fallback source

#### Scenario: Offset numbering
- **WHEN** the failed source numbers a season 13 to 24, another source numbers the same AniList entry 1 to 12, and episode 15 failed
- **THEN** the player plays episode 3 from the other source

#### Scenario: Episode not out yet on the other source
- **WHEN** the only source carrying the show lists episodes 1 to 7 and episode 8 failed
- **THEN** that source is passed over

### Requirement: Continue where playback stopped
When fallback starts after the episode had begun playing, the player SHALL resume the fallback stream at the last position reached. The quality choice SHALL follow the user's preferred quality, as for any episode.

#### Scenario: Mid-episode switch
- **WHEN** an episode drops at 12:30, reconnects fail and fallback finds another source
- **THEN** playback continues from 12:30 on the other source

### Requirement: Stay on the working source
After a successful fallback, the player SHALL keep using the fallback source for later episodes in the same player session. The show's page SHALL keep its original source. The next time the player opens, it SHALL start from the page's source again.

#### Scenario: Next episode after a switch
- **WHEN** episode 5 switched to another source and the user goes on to episode 6
- **THEN** episode 6 is looked up on that other source

#### Scenario: Back to the show page
- **WHEN** the user leaves the player after a fallback
- **THEN** the show page still lists episodes from its original source

### Requirement: Progress stays with the show
Watch progress saved after a fallback SHALL stay in the same show's history. It SHALL record the source actually used, so continuing from history opens the source that worked.

#### Scenario: History after a switch
- **WHEN** episode 5 of AniList entry 123 finishes on a fallback source
- **THEN** the show's history marks episode 5 watched, and continuing the show opens the fallback source

#### Scenario: History after an offset switch
- **WHEN** episode 15 plays as episode 3 on the fallback source
- **THEN** the original show page recognizes the progress as episode 15, and Continue watching translates the history episode to the fallback source's numbering

### Requirement: Visible fallback status
While fallback is looking for or switching to another source, the player SHALL say so on screen and name the source it switches to. It SHALL NOT interrupt with a dialog.

#### Scenario: Switching
- **WHEN** fallback finds the episode on another source
- **THEN** the loading screen names that source while the stream loads

### Requirement: Manual try on a slow source
While the player waits on a slow source before the first frame, it SHALL offer a **Try another source** action that starts the same fallback lookup at once, without waiting for the slow request to fail.

#### Scenario: User gives up waiting
- **WHEN** the source has been slow long enough for the slow hint to show and the user chooses **Try another source**
- **THEN** the player drops the pending request and starts the fallback lookup

### Requirement: Error when no source works
When no other source yields a playable episode, the player SHALL show the error card, naming the sources it tried. The card's existing **Retry** and quality actions SHALL stay available.

#### Scenario: Every source fails
- **WHEN** the episode fails on its own source and fallback finds no other source that plays it
- **THEN** the error card shows the original error and lists the sources tried

#### Scenario: No other source carries the show
- **WHEN** no other enabled source has a series matching the show's AniList entry
- **THEN** the error card appears after the lookup and says no other source has the episode

### Requirement: Fallback is per device in watch together
During watch together, a fallback SHALL change only this device's source. It SHALL NOT change the show shared with the party. The device SHALL stay in step by episode number and position. So it SHALL only use a source that numbers the episodes the same way as the party's source.

#### Scenario: Member falls back
- **WHEN** a party member's source fails and fallback switches them to another source
- **THEN** other members keep their own source, and the member keeps following the party's episode and position

#### Scenario: Offset source in a party
- **WHEN** during watch together the only matching source numbers the episodes from a different starting point
- **THEN** that source is passed over
