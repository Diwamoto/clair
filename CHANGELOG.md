# Changelog

All notable changes to Clair are documented here. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and versions follow
[Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

## [0.105.0] - 2027-01-03

### Added
- Before a Mate asks you something, it has a reader who knows nothing of the work go over the question, and rewrites what that reader could not follow. Questions also explain their terms and numbers, and keep what was checked apart from what is a guess.

### Changed
- Write a request or reply as it will look: bold, code, links and lists show in place while the Markdown marks stay out of sight. The strip of format buttons is gone; the keys (⌘B, ⌘I and the rest) still work.
- A calmer look across the app, with one scale for spacing, corners and text. A selected item looks the same everywhere, and nothing bounces.
- In the Mate list, a request that waits for you no longer sits in a coloured frame: a coloured word says what it needs. A white dot marks unread, and red only means stopped.
- A conversation has a one-line header. Its question shows one main button, with sending it back and leaving it to the Mate behind "…".
- Changes lists staged and changed files one to a line, and the commit button says how many files it commits. The commit graph opens from History at the bottom.
- The command palette shows one name a row, with the command-line name on the selected row only.
- Resting the pointer on an icon names it after 0.3 seconds instead of 1.5.

### Fixed
- A Mate row dragged over "Later" and brought back to its place is left alone.
- The scrollbar's knob stays inside its bar on macOS 27.

## [0.104.0] - 2026-12-28

### Changed
- A Mate conversation's state, files, subagents, context size and terminal button now sit in one row right above the reply box, instead of at the top. The top keeps the title, its tags and the close button.
- Switching the reply box to the Mate's terminal fades the terminal in instead of popping it up.

## [0.103.0] - 2026-12-26

### Added
- Copy a whole message with one click: point at a request, a reply, a Mate's words or a completion report, and the button at its top right copies all of it as Markdown.
- Rich text pasted into a request or reply, from a web page or a Mate's reply, keeps its headings, lists, bold, links, code and tables as Markdown. Copied code and anything pasted inside a code block stay plain text.

### Changed
- Long conversations open much faster and no longer hold up the window: the latest messages appear first and the older ones fill in above them.
- The Mate list's search answers as you type, without stalling the window, also with chats older than a month included.

### Fixed
- The ⌘⇧I bar keeps the keyboard while it is open. Tab no longer moves to the search field or the editor behind it.

## [0.102.0] - 2026-12-25

### Added
- Choose the repository and the branch separately, at the bottom left. Every folder in `~/Projects` is offered there and in the ⌘⇧I bar, and joins your list once you choose it or ask its Mate.
- ⌘B folds the sidebar to the width of the window's buttons instead of hiding it. The Mate list keeps its faces and times there.

### Changed
- The window has one set of panes and tabs for every repository. Choosing another repository changes the file tree, search and Git on the left, and nothing on the right moves, so what a Mate opened stays where it is.
- The first launch brings the tabs, terminals and chats of all your Projects together, and running terminals keep running. The older layout is kept beside the new one as `workspace.before-….json`. Clair 0.101 and earlier cannot read the new layout: to go back, put that copy in its place first.
- Tabs stand on their own panes instead of in a column. A tab of another repository than the one on the left shows its name.
- The views, the Mate list and settings share one sidebar. Settings opens inside it, beside your work.
- The branch list also offers the repository's worktrees.
- A command from a terminal or chat in Clair works in that one's own folder, whatever is chosen on the left.
- Taking a repository off the list needs its terminals and chats closed first.
- Agents can no longer switch the repository chosen on the left.

### Removed
- The settings for each Project's own layout and for the agents' tab preview, and the command to reorder Projects.

### Fixed
- Scroll bars in Mate, chats, past chats and HTML tools hide while you are not scrolling, also with a mouse attached.
- Saving never writes over a file that something else changed on disk since it was read, also in a repository that is not chosen: Clair reads the file again and says so.
- A layout file that cannot be read is kept as `workspace.unreadable-….json` instead of being written over.

## [0.101.0] - 2026-12-25

### Added
- Going back to a Mate's conversation brings the tabs you had in front beside it to the front again, scrolled into sight. Each conversation remembers its own in each Project, also after a restart. Tabs you closed stay closed.

## [0.100.0] - 2026-12-24

### Added
- Version 0.100 is marked in gold: the number shows over the window once, on the first launch, and the status bar's version stays gold through 0.100.x.
- The `>_` button in a conversation's reply box, or ⌘⇧J, swaps the box for the Mate's own terminal input, for menus, pickers and history. The same button or key brings the box back with your unsent words.
- A conversation's header shows how much context the Mate holds, in yellow from 300k tokens. Press it to compact the conversation.
- Click a picture in the preview to zoom in on that point, drag to move it, or set its size up to 800% with the slider. Pictures from a Mate do the same.
- A TODO added with `clair todo add` waits under 「後で見る」 as a request not started yet. Open it and add words to start its Mate.
- `clair mate close` closes the conversation.

### Changed
- A Mate's conversation has its own column, left of the panes. It stays when you switch Projects, keeps its own width, closes with ⌘W and comes back with ⌘⇧T. A saved layout with a conversation pane opens with it in the column.
- A Mate's question sheet stays above the reply box instead of scrolling away, folds to one line, and keeps the field for your answer in view. The conversation no longer repeats what goes back and forth about it.
- Sending words to a Mate moves its request to the back of the line in the Mate list.
- A finished Mate request no longer shows a card or an unread count in Clair, since the Mate list already shows it. macOS still notifies you while another app is in front, and questions and failures are announced as before.
- The ⌘⇧I bar picks a Mate by its name alone, without `@`.
- Dragging a tab in the tab column moves its pane too.

### Removed
- Opening a second conversation beside the first, with ⌘-click, 「新しいペインで開く」 or `beside=` in `clair mate open`.

### Fixed
- A command starting with `!` runs as a shell command whatever the Mate is doing, also when typed with a full-width ！.
- Stopping a Mate twice in a row no longer shows your earlier messages again.
- Delete in the empty ⌘⇧I bar lets go of the chosen Mate.

## [0.99.0] - 2026-12-24

### Changed
- Conversations with a Mate and agent chats are set at the size of other AI chat apps, with looser lines, wider padding and larger buttons.
- Text in the sidebar, title bar, settings and the rest of the app is one step larger.
- A Mate's face is a rounded square, and faces and icons in the Mate list are larger and fill their rows.
- In a narrow pane, a conversation's header moves the branch and times into its tooltip instead of cutting them short.

### Removed
- The count beside 「過去」 in the Mate list.

### Fixed
- The folding headings in the Mate list line up with its rows.
- The search shortcut no longer wraps when the tab column is narrow.

## [0.98.0] - 2026-12-23

### Added
- Drag a request in the Mate list to 「後で見る」, to 「過去」 or back to the list. The place it would land is ringed while you hold it.
- `clair file open` takes `mode=edit` or `mode=preview`, so an agent can choose whether a file opens to write in or to read.

### Changed
- Files from a Mate open by their type: HTML, SVG and images as a preview, and other text, Markdown too, in the editor ready to write in. Attachments you click in a conversation do the same.
- A Mate's conversation opens as the leftmost pane, with the editor, files and terminals to its right. You can still move panes, and saved layouts stay as they are.
- Usage opens as a window over the middle of the app instead of an editor tab. Esc closes it.
- The ⌘⇧I bar opens in the middle of the window.
- The reply box in a conversation starts at three lines and grows to twelve.

### Fixed
- Typing a reply in a long conversation no longer stutters.
- The folding headings in the Mate list, such as 「後で見る」 and 「ほかの agent」, are as large as the rows' titles, so they can be read.
- A request brought back from 「過去」 stays in the list instead of going straight back when it was done long ago.

### Security
- The name of an SVG file can no longer add markup to the page that previews it.

## [0.97.0] - 2026-12-23

### Changed
- A Mate's agent, and the agents it launches, run in the background instead of adding terminal tabs among your panes. "Open in Terminal" shows one, and ⌘W puts it back with the agent still running.
- Notices, ⌥⇥ and the session list open a Mate request's conversation instead of its terminal.
- Agents you started by hand have their own folding heading in the Mate list, 「ほかの agent」, below the requests and 「後で見る」. A search still covers both.
- A pane closes by itself once its process ends, in every Project and in the background. One that ends within 3 seconds of starting stays, so you can read its error.

### Fixed
- Agents of a Project whose folder is gone no longer stay in the Mate list as running, where clicking them did nothing and they kept the Mac awake.
- Opening a past chat or a file always brings it into sight, even when another pane is maximized or stacked over its editor.
- After you switch Projects, a terminal's status is no longer recorded on a pane of the Project now shown.

## [0.96.0] - 2026-12-22

### Added
- A request that waits on someone else can be put aside under 「後で見る」 from its context menu. Its agent keeps running, and the request comes back by itself once something happens in it.
- The boxes for writing to a Mate have buttons and keys for bold, italic, strikethrough, links, lists, quotes and code. Formatting shows as you type, ⇧Return continues a list and Tab indents it.
- The model menu in a chat and a Mate's box lists each family's versions, not only the newest, and adds Fable. The button names the version in use.

### Changed
- Mate requests, agents you started by hand and past chats are now one list in the sidebar, with one search over all of it. What was put away is under 「過去」 at its foot.
- Clair is one screen: it opens on the Mate list in the sidebar, and conversations open as panes beside your editor and terminals.
- A file a Mate's agent opens appears beside its request's conversation, without changing the Project or taking the keyboard.
- The ⌘⇧I bar keeps a request you haven't sent yet.
- A request can be archived from its context menu in every state.

### Removed
- The separate Mate screen, with its switch button and ⌃⌘0, and its home-folder terminal. ⌘J always opens the Project's terminal.
- The agents panel, replaced by the Mate list.

### Fixed
- 「完了にする」 takes effect at once, even while the agent is still working or a question is open.
- A request no longer stays 「作業中」 until Clair restarts after its agent stopped on an error, or stays waiting after you answered a permission in the terminal.
- A reply that starts with a list reaches a Mate whose session had ended.
- Picking a Mate with @ in the ⌘⇧I bar no longer leaves the @ word behind.

## [0.95.0] - 2026-12-22

### Added
- A Mate request's conversation opens as a pane beside your editor and terminals, whichever Project it belongs to: ⌘-click it in the Mate list, or right-click and choose 「ペインで開く」. Files opened from that conversation appear beside it.

### Changed
- While you are in the IDE, asking a Mate with ⌘⇧I and opening the thread, or picking a recent request, opens the conversation as a pane instead of switching to the Mate screen.
- Each reply in a Mate thread shows only the files from its own round, with pictures shown as pictures; the rest are folded, and the header's list still has them all. The steps behind a reply fold into one word beside its time.
- A Mate request opens as soon as you press it, and its conversation comes in with a short motion. Reopening one is instant.
- Dragging a divider moves only a line, and the panels resize once when you let go, so dragging stays smooth.
- A Mate's agent keeps running until you archive its request, so work it left in the background is no longer cut off when it reports done.

### Fixed
- The Mate list shows new cards, replies, unread dots and order as they happen, instead of seconds later.
- Claude Code's summary of a compacted conversation no longer appears in a Mate thread or the chat history as your own words, or moves the thread to the top.

## [0.94.1] - 2026-12-22

### Fixed
- Words sent to a Mate are no longer lost when its Claude Code ends before reading them: Clair resumes the thread and hands them over again.
- A Mate whose terminal ended out of sight can be called back, instead of failing because its pane still counted as open.

## [0.94.0] - 2026-12-22

### Added
- The Mate list's open archive can be grouped by Mate or by day, from a menu beside 「アーカイブ」. The choice is remembered.
- A request's context menu in the Mate list has 「Finder で表示」, which opens the folder holding that request's files.

### Changed
- New TODO cards get short file names that are easy to type: the title's English words, or today's date when it has none. Existing cards keep their names.
- The Mate thread column can be dragged as wide as you like, down to hiding the request list.

### Fixed
- The activity bar takes clicks again on the Mate screen.

## [0.93.1] - 2026-12-22

### Fixed
- A Mate thread moves to the top of the list as soon as you write in it.

## [0.93.0] - 2026-12-21

### Changed
- Opening the Mate list's archive slides it up from the column's foot into its own scrolling area below the 「アーカイブ」 bar, instead of adding it after the oldest request.
- Switching between the IDE and the Mate screen no longer resizes the terminals, so agents' screens don't redraw on every switch.

### Fixed
- Long lines in a Mate chat's code blocks wrap instead of being cut off.

## [0.92.0] - 2026-12-21

### Added
- The Mate screen's right column splits like the IDE's panes: ⌘D and ⌘⇧D put a shell to the right of or below the focused pane, ⌃⌘D stacks one onto it, pane headers drag to another pane's edge or centre, and the dividers resize (double-click to even them out).
- A Mate's question in the thread can be sent back with an optional reason, so the Mate rewrites and asks again, or set aside.
- A Mate's choice question ends with a "My own answer" row, so you can answer in your own words instead of picking one of its options.

### Changed
- Searching the Mate list keeps up with typing: a card's notes are read again only when they change.

### Fixed
- Sending words to a Mate whose Claude Code has already ended resumes its thread instead of failing.
- Double-clicking anywhere across the top of the window zooms it, not only over the tab row.
- A done Mate's pane stays open while a background task it started is still running, so the task's notification can still wake the Mate.
- A Mate's messages in the thread show the same face as the list and the header.

## [0.91.1] - 2026-12-19

### Fixed
- Terminals stay responsive while a build keeps every core busy, instead of occasionally stalling for five seconds before catching up.
- Closing Settings no longer slides the panel away behind the workbench.
- The Mate message box's newline hint reads "New line" in English.

## [0.91.0] - 2026-12-18

### Changed
- The Mate message box reacts while you write: it lifts and its edge brightens when focused, the send button pops in once there are words, and "⇧↩ for a new line" appears below it while you type.
- A Mate's question in the thread does the same: its fields brighten while you write in them, "Ask about this question" puts the cursor in its field, choices change smoothly, and the decide and send buttons pop in once they can be pressed.

## [0.90.0] - 2026-12-18

### Changed
- Each request's face in the Mate list is larger, shows its state with a mouth as well as its eyes, and carries a badge on the bottom-right (check, dots, question mark, exclamation mark, dash), so done, working, asking, stopped and not started read at a glance.
- The small status icon beside each request's time matches the text size.

## [0.89.3] - 2026-12-18

### Fixed
- The editor on the Mate screen no longer lags when typing, pasting, switching or closing tabs.

## [0.89.2] - 2026-12-18

### Fixed
- Running /clear in a Mate thread now also closes that Mate's pane in the IDE.
- The Mate columns resize from anywhere in the gap between them, the right column can be dragged shut, and double-clicking the gap resets its width.

## [0.89.1] - 2026-12-18

### Changed
- The Mate list puts the latest request at the top, and the archive bar stays at the foot of the column.
- Mate list rows and thread messages get more vertical room, so they no longer feel cramped.

## [0.89.0] - 2026-12-18

### Changed
- The Mate list is one list without section headings: the latest request sits at the bottom, and each row shows its state with a coloured icon (working, not started, done, asking, stopped) next to the red unread dot. Archiving all read done requests moves to the top of the list.

## [0.88.2] - 2026-12-18

### Fixed
- Opening a file from a Mate thread in the editor, or switching to the Mate screen with such a file in front, no longer sends the window back to the IDE.

## [0.88.1] - 2026-12-18

### Fixed
- Ships the changes listed under 0.87.0 and 0.88.0, which were not published.

## [0.88.0] - 2026-12-18

### Added
- The new-request draft can add a Project: a 「Project を追加」 chip on the 宛先 row picks a folder, and the `@` list offers folders under ~/Projects that are not Projects yet.

### Changed
- The notice panel matches the other glass side panels, with an unread badge, icon buttons and an empty state.
- Images pasted into a Mate's reply box show as 120pt thumbnails that keep their shape.

### Fixed
- Stopping a Mate stops it at once, and the next words no longer repeat the stopped prompt in the thread.
- A Mate thread's file switches between preview and editor in its own tab instead of opening a second tab, and the thread's attachments stay listed while the Mate works.
- Text files in the Mate file view are coloured like the editor, with line numbers.
- When a stack's tab row overflows, it shows the tab count with a menu of every tab.

## [0.87.0] - 2026-12-17

### Added
- A Mate request gets a short summary title when it starts.
- Typing a `!` command in a thread's reply box runs it in Claude Code's bash mode.
- A Mate can read another request's conversation.
- Every row in the Mate list shows the time since its last write, so a waiting request shows how long it has waited.
- A thread's reply box suggests skills, and `/clear` deletes the thread and opens a new request.
- Unread requests get their own section in the Mate list.

### Changed
- The Mate list reads bottom-up: requests, unread, done, then what waits on you.
- The archive opens in place at the bottom of the Mate list instead of on a separate screen.

### Removed
- The floating decision-sheet panel and the status bar's 判断する button; decision sheets are answered in the Mate thread.

### Fixed
- A question a Mate asks after its report now shows in the thread.
- The Mate list picks up changes made outside the card files, such as decision sheets and artifacts.

## [0.86.0] - 2026-12-17

### Changed
- The Mate screen's right column stacks everything it opens (files, a thread's previews, shells) like the IDE's stack: ⌘D / ⌘⇧D / ⌃⌘D add a shell, ⌥⌘→/← and ⌃Tab cycle, ⌘W closes the front one, and ⌘J hides or brings back the column.

### Fixed
- The Mate screen shows the activity bar beside the tab column like the IDE, and its wallpaper no longer has a lighter band beside the tab column.

## [0.85.0] - 2026-12-17

### Added
- Specialist Mates: a Mate that holds one skill instead of a Project, defined in `~/.clair/specialists/<name>.md`, joins the Mate lists after the Projects' Mates.
- Settings lists your schedules with a delete button for each, and a notice appears when a schedule starts.
- Links in a Mate's report and questions open: web pages in the browser, files in Clair at the linked line.
- Clicking anywhere on an open thread puts the cursor in its reply box.
- A question's answer, note and ask-about fields take Shift+Return newlines.
- A Mate thread shows as unread again when its Mate replies after you last opened it.

### Changed
- Markdown opens rendered in its own editor; the corner button or ⌘⇧V switches the same pane between preview and code.
- What a Mate's agent opens (files, previews, tools) shows in that request's thread on the Mate screen instead of pulling the window to the IDE.
- The Mate screen's right column shows one thing at a time — a file, a thread's preview or the scratch shell — under the same header as the IDE's panes; ⌘J swaps the shell in or empties the column.
- A Mate's pane closes once its request is done, and the Mate is called back when you reply.
- A Mate's four-line report becomes the report card's rows instead of repeating under it.
- A request no longer tells the Mate to raise a PR; branches, PRs and pushes happen only when asked.

### Fixed
- The status bar shows Claude usage again after the usage service changed its reset-time format.
- The Mate screen reaches the top of the window.
- Report rows no longer overlap the next message, and a report's result line written in the pane keeps its links.
- With many Projects open, every Mate can be picked as a new request's recipient: the chips wrap, and typing @ in the draft lists Mates by name or Project.

## [0.83.0] - 2026-12-17

### Added
- The Mate list is grouped into You / Asked / Done, newest activity first; requests waiting on you are framed and can be answered in place.
- Start a new request with ＋ beside the search field: it opens as a draft with the Mate picked as a chip, kept on this Mac, and becomes its thread once sent.
- Each request shows its reply count ("N replies"), as Slack does.
- Slack keys on the Mate screen: ⌥↑/⌥↓ move between requests, ⌥⇧↑/⌥⇧↓ jump to the next waiting or unread one, and a request can be marked as unread.
- Thread messages are shown as Markdown, and the Mate may reply in it.

### Changed
- The thread header shows the title, a Mate · Project chip in the Project's colour, the branch, and when it was asked and done.
- The Mate's report is a card with its result, a Check / Output / Left table, a PR chip with CI status and the files it left; tool progress folds into a capsule with the tools' icons.
- The single bottom-up channel and its input box are replaced by the list and threads.

### Fixed
- Every file a Mate leaves is listed, also while it asks a question, and other text files preview as monospaced text.

## [0.82.2] - 2026-12-16

### Changed
- In the Mate screen's boxes, Return (or ⌘Return) sends and Shift+Return breaks the line; Return while typing in an input method only commits the text.

### Fixed
- A reply in a thread reaches the Mate's own terminal reliably, even when another Project has a pane with the same id; a busy Mate is stopped first, a Mate whose Claude Code has exited is restarted, and a reply that cannot be delivered is kept instead of lost.
- The thread's reply box no longer lags while typing, keeps each thread's unsent words and images, takes focus when the thread opens or the box is clicked, and keeps words that fail to send.
- The Mate screen stays readable in a narrow window with files open.
- A stack's tab row stays inside its pane in a narrow window, scrolling sideways to the selected tab.

## [0.82.1] - 2026-12-16

### Fixed
- A finished request shows as working again, in the list and the thread, while its agent reports working.
- ⌘↩ sends and ↩ breaks the line even with Caps Lock on or the fn key involved.
- The recipient pill shows only the face, since the name is already in the text as @name.

## [0.82.0] - 2026-12-16

### Added
- Pick a request's recipient from a popover of faces and names; it stays in the text as @name, and Backspace removes it.
- Move the Mate's docked terminal beside the thread, or back under it, from its header.

### Changed
- Chat messages show in full instead of folding past 140 characters.

### Fixed
- The archive box lists requests you archived.

## [0.81.0] - 2026-12-16

### Added
- Add a Mate from the Mate screen: the ＋ on Channels opens a folder as a Project.
- The Mate's docked terminal has a header, and ⌘D splits it into side-by-side shells.
- A thread whose Mate is working shows a stop button.
- Typing / in a request also suggests your own ~/.claude and ~/.agents skills.
- Rows, pills and buttons on the Mate screen react to hover and press.

### Changed
- Every request appears in one Slack-style channel instead of per-Mate channels.
- The Mate screen's box breaks the line with Return and sends with ⌘Return; the ask field and Mate boxes take Shift+Return for a new line.
- A Mate commits on the current branch, and branches, opens PRs or pushes only when asked.

### Fixed
- The recipient pill lines up with the composer's placeholder.

## [0.80.0] - 2026-12-16

### Added
- Pick the model and effort a Mate's request starts with.
- Typing / in a request suggests the repository's skills.
- A Mate's macOS notification comes from the Mate, and its agent pane wears the Mate's face and name.
- Drag the gaps between the Mate screen's columns to resize them.

### Changed
- The Mate box sits on one row, like Slack.
- A Mate's agent opens as a background tab instead of a split.

### Fixed
- Archiving a request closes its thread, and archived threads no longer take messages.
- The View thread row shows its box under the pointer.

## [0.78.0] - 2026-12-15

### Added
- The Mate screen works like Slack: All requests and a channel per Mate on the left, the request list or the channel's timeline in the middle, and the open thread on the right.
- Make a request from a box at the bottom of the list (@ picks the Mate in All requests); attached pictures sit in a tray above your words, and the thread's reply box works the same way.
- Pages, pictures and notes a Mate made open in a panel beside its thread, with a button to open them in the editor.
- Finished requests can be archived, one at a time or all at once; a search still finds them and they can be unarchived.
- Each request row shows its Project under the latest message.
- An × on a hovered My Tools row moves the page to the Trash.

### Changed
- The Mate screen shows only requests made as Mate requests, in one list with the newest activity first and what waits on you framed in amber.
- Threads read like Slack: avatars, names and times, grouped runs of messages, tool calls folded into the progress row, and reports and decision sheets kept where they happened.
- A message you send shows at once while on its way, and a resumed conversation keeps the old thread on screen until the new one loads.
- Archiving a request also closes its agent and ends its session.
- Status bar items are plain text instead of capsules.

### Fixed
- Opening a file with no editor open gives the new left-hand editor one column's width instead of 62% of the window.
- The glass panels no longer cast a grey band across the status bar.

## [0.77.0] - 2026-12-15

### Added
- The Mate screen: each Project gets a Mate with a short name and an eyes-only face, and every request becomes a thread you can filter by Mate and search.
- Cmd-Shift-I opens a request bar from any screen: pick a Mate with @, send the selected lines or open file along, and undo from the toast.
- A request's thread shows the agent's conversation, its tool progress and its permission prompts with Allow / Deny, and a finished thread can be continued.
- Paste or drop images and files into the request bar and the thread.
- Each Mate keeps notes per Project, keeps its replies short, and works in its own worktree when another request of the same Project is running.
- ⌘F searches the focused HTML, Markdown and CSV / TSV previews.

### Changed
- The Mate screen replaces the board.
- The decision sheet reads like a message, top to bottom, shows "N / M 決めた" progress, marks each decision, and ends on a list of everything you decided.
- The folded tab column's search grows smoothly into its field on hover.

### Removed
- The horizontal tab layout: tabs are always in the side column.

### Fixed
- 見送る moves on to the next waiting decision sheet instead of closing the panel.
- The explorer no longer draws a stray guide line under the project root.

## [0.76.0] - 2026-12-14

### Added
- Drag a tab onto another tab of the same stack to reorder the stack's tabs.
- Right-click a terminal's header or tab to see and copy its key, so you can point an agent at it.
- Agents can list every terminal pane, including plain shells, and read their output.
- A decision sheet can be set aside unanswered with 見送る in its header.
- The HTML preview shows the viewport size while you resize it, and right-click › Phone view lays the page out at 390 × 844.

### Changed
- Scroll bars are drawn as a slim pill clear of the panel's rounded corners.

### Fixed
- Reopening a file that changed on disk now shows the new contents instead of a stale copy (unsaved edits are still kept).
- The explorer's panel header lines up with every other sidebar panel's.

## [0.75.0] - 2026-12-13

### Added
- Settings > General > Workspace has an "Excluded files" list (name globs, default `.DS_Store`); the explorer now lists everything else, dimming git-ignored folders until opened.

### Changed
- Sidebar panels open with a header (icon, title, count badge and their main action), and an empty section shows a card saying what is empty and how to fill it.

### Fixed
- The explorer no longer drops a folder listed right after a hidden file such as `.DS_Store`, and folders ignored by a repository cloned inside the project are handled like the project's own.
- After a Mac restart, an agent the daemon resumes no longer shows a blank screen until its pane is resized.
- Panes stay at least 280 pt wide while the pane area scrolls sideways, even after repeated splits.

## [0.74.0] - 2026-12-10

### Added
- ⌃⌘D opens a new pane stacked on the focused one.
- Every ⌘K row shows its English command name on the right and can be found by it in any UI language; docs/commands.md lists every command.
- Clair Agent chats appear in the board's Other agents column; clicking one opens its chat pane.
- Chat folds a long message behind Show more, and a long paste into a single token in the input box.

### Changed
- **Breaking:** the `clair` CLI takes commands only as snake_case subcommands (`clair pane split_right`, `clair settings set soft_wrap on`). The dotted (`clair pane.splitRight`) and camelCase (`clair pane splitRight`) forms are now usage errors; update scripts accordingly. ⌘K, `clair help` and the docs use the same spelling.
- Status bar hovers are drawn as Clair sheets with a header, a structured body and a hint band, instead of system popovers.

### Fixed
- ⌘=, ⌘- and ⌘0 resize a chat pane like any other pane.
- `clair agent sandboxes prune` and `clair preview reload` run the right commands.

## [0.73.0] - 2026-12-08

### Changed
- Chat reads like an IDE agent panel: one full-width column with your messages as bordered cards, tool calls as plain lines, and the transcript and input at 13 pt.

### Fixed
- The explorer's project root name is drawn at the normal row size again instead of as a tiny section heading.

## [0.72.0] - 2026-12-08

### Added
- When panes are wider than the window, a tab at the top-right edge opens a to-scale minimap of them; drag, click or scroll over it to move around. It replaces the pane area's horizontal scroller.
- Clicking Clair behind an open decision sheet folds it into a pill in the bottom-right corner; clicking the pill opens it again with half-written answers intact.
- A decision sheet can show its background (what the work is, where it stands and why it is asking) above each question.

### Changed
- Chat fills the pane: the agent's side keeps to the left edge and your messages to the right.
- Chat replies use the primary text colour, and inline code is slightly smaller and coloured, in the Markdown preview too.

### Fixed
- Closing a pane or moving focus no longer switches a stack to a different tab.

## [0.71.0] - 2026-12-07

### Added
- In the decision sheet, clicking the chip of a question still in the queue opens it, and hovering an option with a look previews that look on the wide side.

### Changed
- Every file you open (explorer, Quick Open, go to definition, agents, the CLI) gets its own editor pane stacked onto the current editor instead of replacing what that editor shows. A file tab in the titlebar focuses its editor, dragging it moves the pane, and closing the pane closes the tab (asking first about unsaved edits).
- A stacked pane's tab can be dropped on its own frame's edges to leave the stack and split that way.
- The decision sheet answers the pointer like the rest of the chrome: options, buttons and chips highlight on hover and sink on press, chips show their full prompt and options their ⌥⌘N key on hover, and picking an option or opening a form eases in (off with reduced motion).
- Gitignored folders show in the explorer as dimmed folders and are read only when you open them, so rescans no longer read their contents.

### Fixed
- Editor tabs for files outside the Project or in skipped folders no longer disappear after a restart.
- The decision sheet's border hugs its content when only the question column shows.
- Sending a question back from the decision sheet now submits even when the message is long.

## [0.70.0] - 2026-12-07

### Changed
- Editor panes carry the same pane header as other panes (file name, drag grip, close button), so they can be moved, stacked, swapped and closed like any pane; the editor no longer has to stay at the left edge.

## [0.69.0] - 2026-12-07

### Added
- While a decision sheet waits on you, the status bar shows 判断する(N 問): click it to reopen the sheet (cycling through cards when several wait), or hover it to list each waiting card and its open questions.
- The decision sheet has keyboard shortcuts: ⌥⌘1–9 picks an option, ⌥⌘A asks, ⌥⌘R sends back, and Esc leaves the form before closing the sheet.
- Opening an HTML preview in a Project that already shows a preview pane stacks it onto that pane instead of splitting another column.

### Changed
- The decision sheet lays its explanation out as cards across the wide side, with the reason for the recommendation highlighted under them; asking about or sending back a question shades the options, and the buttons sit right under the question.
- Pane headers and stacked-pane tabs are taller, so panes are easier to pick, drag and close.
- An unfocused terminal's header stays at full strength; only its body dims.

### Fixed
- After an app restart, a terminal pane shows its program's title again instead of "Terminal".
- HTML previews and tools opened by an agent stay in the agent's own Project and no longer switch the shown Project, move focus, or bring Clair to the front.

## [0.68.1] - 2026-12-07

### Fixed
- Re-release of 0.68.0, whose build was stopped by an unstable internal test; the app itself is unchanged (0.68.0 was never published, so its changes ship here).

## [0.68.0] - 2026-12-07

### Added
- Board cards and the other-agents rows take their Project's tab-group colour, so cards read by Project at a glance; cards with no open Project stay grey.

### Changed
- The settings inspector is wider (400pt) so long notes wrap less, and a 設定中 badge shows at the top of the workbench while settings are open.

### Fixed
- A Claude Code you started by hand in a Clair terminal now resumes its conversation after a Mac restart instead of coming back as a bare shell.
- A settings row with a three-option control no longer squeezes its label to one character per line or hides the rows below it.

## [0.67.0] - 2026-12-06

### Added
- Settings open as a 330pt inspector over the live workbench (⌘,): a System Settings style section list, grouped rows, a search field, and the pane a row changes outlined while you point at it. Usage opens as an editor tab.
- A pane frame can hold several panes behind a tab row (⌃⌘S to stack, ⌥⌘→ / ⌥⌘← to switch); drop a pane on another's centre to stack it.
- The decision sheet answers one question at a time: ask the agent about it, or send it back with a reason. It opens wide and window-tall, with the explanation on the left and the question on the right, and questions can carry an HTML material. Chat panes can ask through it too.
- Agents launched in a Clair terminal get Clair's rules automatically, and Clair ships to Claude Code as one plugin (`clair@clair`) with a short cheat sheet of common operations, replacing the old one-by-one installs.
- Card agents work as subordinates: they confirm what they need up front, ask only through the decision sheet, and end with a 4-line report. A finished card shows the report with its PR and the PR's CI state.
- Once a card's PR is merged or closed, Clair removes the card's worktree and branch; a bundled `clair-sweep` skill cleans up the rest.
- A terminal Claude Code's panel row shows what it is doing: its first prompt as the title, the last tool call, and the turn's time.
- Pick the file language from a searchable flat list in the status bar.
- Selecting a commit shows its diff in a side view beside the commit graph.
- The chat pane is named Clair Agent.

### Changed
- Pane headers show what runs there (the agent's icon, the chat's first request) with quieter controls.
- An empty chat shows only the input, centred; what the chat is doing moves under the last reply.
- Sidebar headings are brighter, and the Debug panel shows only what is relevant.
- The usage chart draws one line per weekday across 24 hours.
- The editor hides the vertical scroller while the minimap is shown.
- The Markdown preview is drawn dark only.

### Fixed
- ⌘⇧T reopens closed previews, split editors, chat panes and Claude Code terminals (resuming their session).

## [0.66.0] - 2026-12-04

### Added
- Claude Code chats open as their own pane (File > New Chat, ⌃⌘N), so several chats can sit side by side like terminals.
- The chat pane is redesigned: a status bar at the top with a timer and Stop, tool calls folded into one card per run, and an input row with the permission mode (Shift-Tab to cycle), a context-usage ring with "compact now", and model and effort pickers.
- Images and files can be attached to a chat with the + button, paste from Finder or drag and drop; the editor's selection is offered as an attachment too.
- Before the first message, a new chat lets you choose where it runs: a Project, the Project root, an open worktree, a new worktree, a folder, or ~/Projects without a Project.
- Esc or Ctrl+C stops a running chat turn, as in the Claude Code CLI; a message sent mid-turn waits and goes out when the turn ends.
- Resuming a chat opens it in the folder it last ran in, and asks before falling back to the Project root if that folder is gone.
- Chats appear in the Agents panel next to terminal agents, with a status dot and a line saying what each is doing or waiting on; rows waiting on you rise to the top.
- The status bar shows how many agents and chats are waiting on you, and Option-Tab (Pane > Next Waiting Agent) jumps between them.
- Agents panel rows: "+ Chat" buttons, Cmd-click to move a pane beside the focused one, close on hover, and a working chat's elapsed time.

### Changed
- When the window is too narrow for every pane, the pane area scrolls sideways instead of squeezing panes to empty cards.
- Agent screens on vertical tabs show the last 10 rows.

### Fixed
- Opening a folder from Finder uses the open window instead of creating a new one.
- Clicking a tab, pane header or file row in an inactive Clair window now brings Clair to the front.

## [0.65.2] - 2026-12-03

### Changed
- Files with long lines or non-ASCII text (such as Japanese comments) open and type much faster.

### Fixed
- ⌘D splits the editor pane again instead of selecting the next occurrence.
- Drag-selecting past the top or bottom of the editor now scrolls and keeps extending the selection.
- Terminal panes no longer end when the daemon times out or hiccups while reattaching; a pane that lost the daemon reconnects on any key.

## [0.65.1] - 2026-12-03

### Fixed
- Closing the last tab no longer opens a New File that keeps coming back; the empty editor is only placed when a Project opens.

## [0.65.0] - 2026-12-01

### Added
- Large ignored folders (over 1000 files, such as `data/` or a build cache) now show in the explorer as dimmed folders and load fully when opened.
- Files and folders have an "Add to .gitignore" item in the explorer menu.
- Folders can be opened from Finder's Open With, by dropping them on the Dock icon, or by dropping them on the project tab strip.

### Fixed
- Closing the New File tab no longer opens Untitled-2, Untitled-3, … endlessly.

## [0.64.1] - 2026-12-01

### Fixed
- Closing the last tab beside other panes opens a New File instead of the home screen.
- Opening an HTML preview that is already open reloads it instead of reopening the file.
- Panes re-equalize whenever the pane count changes, not only on splits and closes.
- The board no longer re-parses terminal rows every second on the main thread.

## [0.64.0] - 2026-12-01

### Added
- A chat view for Claude Code agents; "open as chat" on a running Claude terminal branches its conversation into a new session instead of sharing one with the terminal.
- Claude Code subagents are shown under their parent agent.
- A minimap at the editor's right edge (Settings > Editor > Show minimap to turn it off).
- Install or override language servers from the status bar.
- Browse HTML tools as searchable preview cards with live thumbnails.
- The board / IDE switch, sidebar panels and HTML preview reload are now commands: palette, rebindable keys and CLI.
- The folded agent tab column draws a minimap of the agent's screen.
- Mark a board card done from its right-click menu.
- Agents can use Clair's MCP tools and HTML tools without approval prompts, via the existing auto-approve setting.

### Changed
- The agent list has more spacing and colour: tinted running cards, status pills and coloured capsules.
- Liquid Glass is now the only chrome; the 素材 and 外観 settings are removed and the shell is always dark.
- Terminal scrollback accepts any line count (0–1,000,000, default 10,000) and is now actually applied.
- The board / IDE switch has distinct icons.

### Fixed
- The board no longer sits under the traffic lights with a folded tab column.
- Hovering an always-shown agent tab highlights the whole card.
- Non-preset font sizes survive relaunch.
- Release updates are signed with a stable certificate so macOS privacy grants survive updates.

## [0.63.0] - 2026-11-30

### Changed
- Clearer activity-bar icons: chats show speech bubbles, HTML tools a hammer and debug a play button.

## [0.62.0] - 2026-11-30

### Added
- Syntax highlighting for 36 more languages, including C++, C#, Kotlin, Dart, Lua, Elixir, Zig, Haskell, Scala, Perl, R, Nix, Vue, Svelte, XML, GraphQL, Protobuf, zsh, fish, PowerShell, Dockerfile, Makefile, CMake, INI, nginx and ssh config; files such as Makefile, .zshrc and .env are recognised by name.
- CSV and TSV files colour each column differently so rows are easy to read.
- The status-bar language menu groups languages into submenus and shows each language's icon; more languages get their own icon in the file tree.
- ⌘R on a focused HTML preview reloads just that page instead of restarting the window.

### Changed
- A new Project opens with the explorer and editor plus a terminal in the Project root; a setting lets you keep the old empty start.

### Fixed
- `clair preview` and `clair tool` run from an agent open their pane in that agent's Project instead of whichever Project is showing.
- With the vertical tab column folded, the board header no longer sits under the window's traffic-light buttons.
- Clicking inside an HTML preview focuses its pane.

## [0.61.1] - 2026-11-30

### Fixed
- Agent screen previews on the board and in the vertical tab column stay inside their column instead of spilling out and overlapping.

## [0.61.0] - 2026-11-30

### Added
- Settings shows a preview of the chosen font under the editor and terminal font pickers.

### Changed
- Editor and terminal font sizes accept any value from 1 to 100 pt, fractions included, instead of a fixed list.
- ⌘= / ⌘- now zoom only the focused pane, and ⌘0 returns it to the font size setting. Zoomed panes follow when the setting changes.

### Fixed
- Pressing Return to commit Japanese input such as 「？」 no longer also sends Enter to the terminal.
- With the vertical tab column folded, the board reaches the top of the window.
- An agent tab's always-on preview is one card with its tab: clicking anywhere on it focuses the pane, and it keeps its height in the folded column.

## [0.60.0] - 2026-11-30

### Added
- Agent tabs in the vertical tab column can preview the last lines of their terminal: on hover (default), always below the tab, or never (Settings > General).

## [0.59.1] - 2026-11-30

### Fixed
- With vertical tabs folded, hovering the tab rail shows the full tab column over the activity bar and sidebar again instead of behind them.

## [0.59.0] - 2026-11-30

### Added
- The editor font picker now lists every installed font family, not just monospaced ones. The terminal font still lists monospaced fonts only.

### Changed
- Clair stays responsive while agents are busy: typing, moving the caret, terminal title updates and agent reports no longer redraw the whole window.

### Fixed
- `clair open` with several paths now opens each of them in order, instead of printing usage and opening nothing.
- Folders named `target` now show in the explorer.
- ⌘F puts the cursor in the find field as soon as the panel opens.
- The main window reopens at its last size and position after it was closed and opened again.

## [0.58.0] - 2026-11-27

### Added
- An HTML tools panel in the sidebar: tools that ship with Clair and your own HTML files, each opened in a pane of its own. Drop `.html` files on the panel to add them.
- A built-in Terraform Plan Picker: paste a `terraform` or `terragrunt` plan, pick resources one by one or in bulk, and copy an apply command with `-target` for just those.
- Agents can add and open HTML tools with `clair tool add` and `clair tool open` (after your approval), and the bundled preview skill now shows generated HTML this way.

## [0.57.1] - 2026-11-27

### Fixed
- HTML previews now show their styles as soon as they open, instead of staying blank or unstyled until the file is edited.
- HTML files outside the Project (such as an agent's artifact opened with `clair preview`) load their stylesheets, scripts and data files from their own folder; `fetch` and JavaScript modules work there too.

## [0.57.0] - 2026-11-26

### Added
- Type a request in the board's request field to create a card in a chosen Project and start its agent right away.
- Clicking a card opens its agent's terminal so you can continue the conversation; a card whose agent has stopped resumes its earlier session.

### Changed
- Each board card is now one agent that takes the request from investigation to a verified result. Columns show the card's state (Inbox, running, waiting on a decision, done, not done) instead of stages, so cards are no longer dragged between them.
- Finished cards show just the result, the reason and whether a decision is still open.

### Removed
- The staged board pipeline: moving cards between stages, automatic advancing, per-column skills and the concierge agent with its settings and board news. Existing cards still load.

### Fixed
- An idle Clair no longer keeps one CPU core busy rescanning Projects in the background.

## [0.56.0] - 2026-11-26

### Added
- The status bar shows a file's language as a menu: pick one to override the detected language for that file. Highlighting, the language server and formatting all follow it, and the choice is remembered with the workspace.
- JSON and SQL files format with built-in formatters, no external tool needed. Invalid JSON now reports a syntax error instead of silently doing nothing.

### Changed
- Folding the vertical tab column now only slides its width, so tabs stay in place. Folded groups keep their colour line and initial, and the hover peek opens faster.
- The board/IDE switch lives in the vertical tab column, and when the titlebar strip has nothing left in it, it goes away so the sidebar and panels reach the top of the window.

## [0.55.0] - 2026-11-25

### Changed
- The vertical tab column now works like Chrome's: names truncate to its width, you can resize it from its edge, fold it to an icon rail, and hover the folded rail to peek it open over the workbench. Groups show as a coloured label with a coloured line down their tabs.
- The usage screen's activity calendar and weekday × hour heatmap now shade by deciles of your own counts, so heavy days stand out instead of everything showing at full strength.

## [0.54.0] - 2026-11-24

### Added
- Settings > General > Tab layout = Vertical moves the Project tabs out of the titlebar into a column beside the activity bar, with search on top and the command palette and settings at the bottom.

### Changed
- The concierge screen is now a board-only screen. You talk to agents in the IDE's own terminals, and a card's ask / make-PR is typed into the focused IDE terminal.
- The usage screen is now in colour: each overview card has its own accent, the activity calendar and heatmap use a green ramp, and the three costliest sessions are ranked gold, silver and bronze.
- Agents can now send input to terminals in any Project, not only the one on screen.
- Scrolling the titlebar tab strip with the mouse wheel now runs the other way.

### Removed
- The concierge chat column, chat list, chat UI toggle and concierge settings card.

## [0.53.0] - 2026-11-18

### Changed
- Under Liquid Glass, the concierge screen's chat list, each concierge pane, the board and the file column are now separate glass cards, like the workbench panes.
- Agents now attach a diagram to each choice on a decision sheet instead of explaining it in prose.

### Fixed
- Notices no longer pile up over an open decision sheet; they wait in the notice panel until it closes.
- The ⌘J scratch terminal on the concierge screen no longer exits as soon as it opens.

## [0.52.0] - 2026-11-18

### Added
- Each multiple-choice question on a decision sheet has its own optional note field, sent to the agent with your choice.

### Changed
- Decision sheets now open as a compact panel in the bottom-right corner instead of a wide tab, and close themselves once you answer. × or Esc closes the panel without answering.

### Fixed
- The overall comment on a decision sheet accepts line breaks (⌘Return still sends).
- The board can be made narrower than its header.

## [0.51.0] - 2026-11-18

### Added
- The concierge's chat list is back next to the Claude Code terminals: every chat with its status at a glance. Picking one focuses its pane or swaps it into the focused pane (a stopped chat resumes), ＋ starts a new chat in a split, and ⌘B folds the list.

## [0.50.0] - 2026-11-18

### Added
- Decision sheets: agents ask you their questions on a board card instead of in a chat or pane. The card shows "判断する", the sheet opens beside the board with the recommended answers preselected and optional HTML previews per option, and one "まとめて回答" sends every answer back to the agent and records it with the card.
- Board cards move on by themselves: once the plan is agreed through the sheet, Plan moves to Impl and a finished Impl moves to Review. Moving a reviewed card to Done stays yours.
- A new CLI concierge greets you above Claude Code's banner.

### Changed
- The Plan agent researches the card itself, confirms its approach with you through a decision sheet, and writes plan.md for the implementing agent rather than for you to read.

### Fixed
- Concierge terminals no longer sit inside a second, nested pane frame.

## [0.49.0] - 2026-11-17

### Changed
- The concierge now runs as Claude Code terminals instead of a chat: each pane is one conversation, split, closed, resized and swapped like the IDE's panes (⌘D, ⌘⇧D, ⌘W). The chat view remains as an experimental setting.
- Board column agents pick their model from the card's difficulty: Sonnet by default, Opus or Fable for complex cards.

## [0.48.0] - 2026-11-17

### Added
- A new concierge chat lets you pick the model and effort before it starts.

### Changed
- Board-card worktrees now fold into their origin project's tab group behind one chip that unfolds them; the active worktree stays visible.

### Fixed
- The preview button now shows on the concierge column's editor, so research and plan notes can be previewed.
- Moving a board card advances its existing card instead of adding a new one per stage.
- Files opened from the board or by agents no longer flood the tab bar with extra projects; an emptied worktree project closes when you switch away.
- The concierge context meter resets after /compact.
- ⌘W in the concierge editor column closes the editor tab instead of the project tab.
- Board card updates go only to the concierge chat that moved the card.
- Agent auto-approve toggles now persist across restarts.

## [0.47.0] - 2026-11-17

### Added
- The concierge effort menu shows the current effort level.
- ⌘W closes the shown concierge chat and keeps it in history; ⌘B folds the chat list and ⌘D opens a new chat.
- Other agents cards on the board show a live screen thumbnail.

### Changed
- Concierge chat list rows are plainer and taller, with an archive action.

### Fixed
- Showing a board card's thumbnail no longer replaces its running agent with a login shell.
- Empty board columns keep their full width so cards can be dropped into them.
- The hidden concierge terminal redraws when it docks in to ask a question.
- The thinking spinner stays until the concierge's reply is shown.

## [0.46.0] - 2026-11-16

### Added
- Inbox cards are added from an inline field at the top of the column: type a title and press Return.
- The concierge is told when a board card finishes, fails or gets blocked.
- Markdown files open as a preview in the concierge editor column.
- Ctrl-Tab cycles the concierge file tabs.
- Finished Plan cards offer an Open plan.md button.

### Changed
- Each board column shows up to 10 cards, with a Show more button for the rest.

## [0.45.0] - 2026-11-16

### Added
- Board cards in the Inbox can be researched first: an agent writes up a go/no-go recommendation while the card stays in the Inbox.
- ⌘J toggles a scratch terminal under the board.
- Concierge chats are listed in a folded vertical rail at the left edge.
- Agents that no board card holds are shown in an "Other agents" column at the right edge of the board.

### Fixed
- A board card's agent starts right away, even when its pane is not on screen.
- A board card stays linked to its agent across a restart of Clair or the Mac.
- Scroll views inside the title bar scroll vertically again; only the tab strip turns the wheel sideways.
- The concierge spinner and Esc keep working while the agent narrates mid-turn.
- An agent interrupted with Esc no longer stays "running" forever, and background rescans of ignored folders are much cheaper.

## [0.44.0] - 2026-11-16

### Added
- The concierge chat's model menu lists the models you have actually used, and a new menu sets the reasoning effort.
- A menu lists every concierge chat.

### Changed
- The concierge chat stays responsive in long conversations: unchanged transcripts are not re-read and only changed replies are redrawn.

### Fixed
- Switching concierge chats scrolls the selected tab into view.
- The tab strip scrolls with trackballs and other devices whose scroll events have no target window.

## [0.43.0] - 2026-11-16

### Added
- Dragging a TODO card onto the concierge chat hands it over by title and file path, so the concierge knows which TODO you mean.

### Changed
- Board column agents now choose the skill for their step themselves.

### Fixed
- Pressing Return to confirm a Japanese (IME) conversion in the concierge chat no longer sends the message early or drops the last character.
- The board's agent band lists every running agent.
- Cards whose agent is blocked now show the attention ring.
- A plain mouse wheel or trackball scrolls the tab strip sideways.
- Agents started by the concierge or a board column open side by side instead of always stacking, and their panes no longer come back blank when Clair is in the background.

## [0.42.0] - 2026-11-15

### Added
- Clair opens on the concierge. A titlebar switch (or ⌃⌘0) moves between the concierge and a Project's workspace, and the chat column can be resized or folded.
- The concierge shows a board of every TODO across Projects in Inbox, Plan, Impl, Review and Done columns. Dragging a card to Plan, Impl or Review starts an agent for that step, and Impl works in its own branch and worktree.
- Board cards show their agent's live screen. Click a card to type to its agent or answer its prompts without leaving the concierge.
- ⌥⌘Y and ⌥⌘N answer the oldest agent waiting for permission. ⌥⌘Y first shows what the agent is asking, and a second press approves.
- Files opened from the concierge appear in an editor column beside the board.
- Each board column can use its own skill per Project, chosen once with the agent and remembered.
- The concierge can start up to three agents per request without asking. Beyond that it shows an approval card.

### Changed
- TODOs live on the concierge board. The TODO sidebar panel and its activity-bar icon are gone.

### Fixed
- Moving a card closes only the agent that card started, never another pane named in the card.
- A card's worktree and branch are cleaned up on Done even after its Project was closed, and only the card's own branch is removed.
- Clair asks before a move stops an agent that is waiting for input.
- A card move that fails part-way no longer leaves the card pointing at a stopped agent.

## [0.41.2] - 2026-11-13

### Fixed
- Large CSV / TSV files in the table editor scroll smoothly and move between cells without lag.

## [0.41.1] - 2026-11-12

### Added
- SQL files connect to the `sqls` language server when it is installed.

### Fixed
- Version 0.41.0 was never published; its changes ship in this release.

## [0.41.0] - 2026-11-12

### Added
- SQL files (`.sql`) get syntax highlighting and folding for statements, subqueries and CTEs.

### Removed
- The right-click menu on panes (split, maximize, close), which ctrl+return also opened by accident. Those actions stay in the command palette and on their shortcuts.

## [0.40.0] - 2026-11-12

### Added
- Clicking an agent tile on the concierge screen opens a quick look of that pane's live terminal, so you can type to the agent or answer its prompt without leaving the concierge. The arrow on the tile still opens the pane in its Project.
- The concierge screen, its chat tabs, the agent tiles and the board cards now animate as they appear, change and move.

### Changed
- When the concierge waits on a permission or question, its terminal docks above the composer and takes the keyboard, so arrow keys and Return answer it while the conversation stays visible.

### Fixed
- A concierge chat no longer goes blank or drops a just-sent request when you switch chat tabs or leave and return to the concierge screen; a new chat waiting on its approval keeps its tab, and a refused approval puts the request back in the composer.

## [0.39.0] - 2026-11-12

### Changed
- A diff opens inside the editor pane instead of covering the whole window, so terminals, previews and the commit graph stay visible beside it. Clicking another pane keeps the diff open, and ⌘W on the diff closes just that diff.

## [0.38.1] - 2026-11-12

### Fixed
- The 0.38.0 build stopped before it was published; this release ships 0.38.0's changes.

## [0.38.0] - 2026-11-12

### Added
- The concierge can run several chats side by side, as tabs; ＋ starts a new one, and each chat resumes after a restart.
- Settings has a card where you can let agents in Clair terminals run chosen commands (launching or messaging agents, closing panes and tabs, and so on) without the approval card. Each command is off by default.

### Changed
- Notice cards slide in from the right, retract after 10 seconds and can be swiped right to dismiss; a dismissed card stays unread in the notice panel.
- Spacing, row heights, text colours and motion follow one consistent scale across the app, settings, review and the mobile app.
- The concierge's "thinking" label no longer shimmers.

### Fixed
- The concierge keeps its chat across Clair restarts.
- The concierge shows when a new chat's first request seems stuck, instead of silently waiting.
- Shift-Return in the concierge composer inserts a newline.
- The concierge asks for a branch only when another agent is working in the same Project.

## [0.37.1] - 2026-11-11

### Fixed
- The 0.37.0 build stopped before it was published; this release ships 0.37.0's changes.

## [0.37.0] - 2026-11-11

### Added
- A board card has "Ask the Concierge", which puts the TODO into the concierge's composer.

### Changed
- The concierge works in its own folder (`~/.clair/concierge` by default) instead of whichever Project is open, and its agents start there too. Saving a changed concierge prompt or folder restarts it.
- A TODO whose agent pane is gone or finished shows as waiting on you instead of running.

### Fixed
- Switching to and from the concierge screen is fast again under Liquid Glass; it no longer rebuilds the whole workspace each time.
- The concierge understands Clair TODOs and starts agents in the TODO's Project.
- Under Liquid Glass, the main panel keeps its gap from the activity rail when the sidebar is hidden or the concierge screen is shown.

## [0.36.2] - 2026-11-11

### Fixed
- The concierge screen no longer shows a sliver of the terminal behind it between the chat and the board.

## [0.36.1] - 2026-11-11

### Fixed
- The 0.36.0 build stopped before it was published; this release ships 0.36.0's changes.

## [0.36.0] - 2026-11-11

### Added
- Drop files into the concierge composer to send them as paths; Cmd-V pastes a clipboard image, and @ completes files from the concierge's folder.
- The concierge chat folds each run of tool calls into one expandable row, and the composer shows the running model, context usage with /compact and /clear, and the conversation's estimated cost.
- The diff view colours code by syntax, marks changed lines with + / −, and heads each file with its icon, path, counts and side.

### Changed
- The concierge has its own screen: the sidebar is hidden there, and the board shows every Project's agent panes as read-only tiles with the last lines of their screen.
- The board is drawn flat on the same ground as the chat, with hairline cards, mono column heads, filter chips for "Waiting on you" and the Project, and an empty state.

## [0.35.0] - 2026-11-10

### Added
- The concierge chat has a model menu that switches the running concierge's model.

### Changed
- The concierge screen keeps the chat on the left and the board on the right, with the concierge's children at the top of the board; a running child pulses, and clicking one opens its terminal. A newly started child is focused automatically.

### Removed
- The manual toggle that put the concierge chat beside the board; it now moves aside on its own.

### Fixed
- Under Liquid Glass, the titlebar tabs, traffic lights and status bar items are centred between the window edge and the panels instead of hugging the edge.

## [0.34.0] - 2026-11-10

### Added
- Esc or Ctrl-C in the concierge chat stops a running turn; the transcript shows it as "Stopped".

### Changed
- Under Liquid Glass, tabs are capsules in one tinted group, the search field is a well, the activity bar floats as a capsule, sidebar rows get indent guides, and buttons, segments and overlays follow the glass look. Classic is unchanged.
- Every sidebar panel uses one type scale, heading, row and input field.

### Fixed
- Clicking any tab (terminal, graph, preview, diff, or the current one) now leaves the concierge chat that covers the panes.
- The source-control sidebar no longer stalls or hangs on a large set of changes.

## [0.33.0] - 2026-11-10

### Added
- A toggle in the concierge chat's corner shows the chat beside the pane board instead of over it, remembered per window.

### Changed
- The concierge's terminal no longer takes a pane in any Project's layout; it stays behind the chat and appears only when it needs your permission or answer.
- Each split pane sits on its own glass card.
- Liquid Glass now covers the Settings screen, and the material choice is localized.
- Sidebar panels share one section heading style and a selection highlight that suits Liquid Glass.

## [0.32.2] - 2026-11-10

### Fixed
- The agent skill Clair installs describes both sandboxed children and interactive children started with a first message.
- Clair 0.32.0 and 0.32.1 failed to build for release; this version ships everything listed under them.

## [0.32.1] - 2026-11-10

### Fixed
- Clair 0.32.0 failed to build for release; this version ships everything listed under 0.32.0.

## [0.32.0] - 2026-11-09

### Added
- One concierge for all of Clair, with its own extra instructions and working folder in Settings; it asks for approval again when what it reads has changed.
- The concierge can start child agents in another Project, and a child can run inside a Docker Sandboxes (sbx) sandbox that is removed when its pane closes.
- Option to open the concierge when Clair starts, and Ctrl-Cmd-0 to switch between the concierge and the workspace.
- A board of staged TODOs across all Projects, with "waiting for you" and Project filters, stage history, plan and review files, and links to the agent pane, the branch changes and the PR.
- TODOs understand workflow keys: stage, lane, retry, branch, pr and agent.
- Liquid Glass material option in Settings.

### Changed
- The home screen draws the Clair mark as vector shapes.

### Security
- Clair decides which terminal a CLI call came from by the calling process, not by what the client claims, and every request goes through the approval gate.

## [0.31.1] - 2026-11-06

### Fixed
- Agent notice cards stack in the bottom-right corner.
- Notices posted by agents open absolute file paths and respect a muted pane.
- Agent context usage uses the right context window for the model, and shows the limit as unknown instead of guessing.
- Agent history records why an agent ended, its meaningful activity, and which window it belonged to.
- History lists chats whose activity overlaps the requested period.
- Scheduled runs launch into their own project without switching the window, report failures, and ask once before running a schedule that agents did not add.
- TODOs with multi-line titles keep their front matter, and save failures are reported.
- Updating bundled skills backs up your changed skill files instead of refusing.

## [0.31.0] - 2026-11-05

### Added
- Agent notices stack in the bottom-left corner, and ⇧⌘H opens a panel listing them.
- Agents can post a Clair notice.
- Agents can list, add and update Clair TODOs.
- Agents can see each agent pane's context usage.
- Agents can list chat history, and the history of agent panes including closed ones.
- Schedules launch an agent or type into an agent pane at set times on chosen days, with an option to run a missed time once on return.

## [0.30.0] - 2026-11-05

### Added
- Split editors each keep their own file, and dropping a file tab on an editor's edge opens it in a new split on that side.
- Folders added to a workspace show as their own sections in the Explorer, and Claude Code agents launched by Clair can see them.
- Terminals show a scrollbar.
- Agents can read any terminal pane's screen, and can type into another agent's pane after your approval.

### Changed
- The concierge chat has a new look: replies render as Markdown with copyable code cards, a working indicator shows while a reply is pending, and an empty chat offers starter requests.
- The history chat shares the concierge's look, and its text scales with the editor font size.
- Windows with many agents writing files stay responsive instead of stalling on repeated rescans.

### Fixed
- Clicking text inside a pane, such as a history chat, now focuses that pane.
- Drop zones shown while dragging a tab disappear as soon as you release the mouse.
- The fallback Claude icon has a transparent background instead of a square.

## [0.29.0] - 2026-11-02

### Added
- `clair --compact` prints each reply as one uncolored line for scripts and agents.
- `--help` works at any depth of a `clair` command.

### Changed
- Every `clair` command now replies with the same JSON shape, reporting success or an error code and message, and its exit code always matches.
- `clair` replies are indented, and colored in a terminal unless `NO_COLOR` is set; piped output stays valid JSON.
- `clair` help and error messages follow the language chosen in Settings.

## [0.28.0] - 2026-10-30

### Added
- Quick Open (⌘P) lists recently opened files first when empty, and matches space-separated words anywhere in the path.
- The search field shows your recent queries while it is empty; click one to search again.

### Fixed
- Terminals ride out brief daemon hiccups instead of ending, and offer to reconnect or restart a pane that was lost.
- MCP approval cards now stay pinned to the bottom-right alongside notices.

## [0.27.0] - 2026-10-29

### Added
- Select several explorer rows at once with ⌘-click, ⇧-click and ⇧-arrow keys.
- Settings > Editor has a Markdown Preview card to pick the preview theme (match app, light or dark) and font size.
- Markdown, CSV and HTML preview panes now appear as titlebar tabs labelled with their file, and stay open when that file's tab is closed.

### Changed
- ⌘N opens an empty, unsaved Untitled tab instead of writing a file to disk, and focuses the editor even when pressed from a terminal; the first ⌘S asks for a name.

## [0.26.1] - 2026-10-26

### Fixed
- Choosing a command in the command palette right after typing could run Split Right instead, adding an extra pane; the palette now runs the row it shows.

## [0.26.0] - 2026-10-26

### Added
- Add, edit, complete and delete TODOs right from the sidebar.
- Settings > AI providers has a switch per agent: agents you switch off disappear from the launch palette, the default-agent picker and the review send menu, and the status bar stops reading their usage.
- Opening the review screen starts a side chat with your default agent beside it, so you can ask questions before sending the review; the chat closes with the review.

## [0.25.0] - 2026-10-23

### Added
- Double-click the divider between panes to make them all equal size.
- A TODO list in the sidebar: each TODO is a Markdown file in `~/.clair/todo`, and agents can add and finish TODOs with the bundled clair-todo skill.

### Fixed
- The version popover in the status bar no longer closes as soon as the pointer leaves the status-bar item, so its update button can be clicked.

## [0.24.0] - 2026-10-23

### Added
- New setting "Equalize panes automatically": after a split (⌘D / ⌘⇧D) or closing a pane, panes are resized to equal shares.
- New setting "Enlarge the focused pane": the pane you focus takes 50–90% (default 60%) of its row or column and the others share the rest.

### Changed
- Equalize Panes now gives every pane in a row or column the same size (three panes get a third each, not 50/25/25).

## [0.23.0] - 2026-10-22

### Changed
- ⌘N opens a new empty file named NewFile1, NewFile2, … right away; you choose its name when you first save it.

### Fixed
- A failed Git action now shows its full error message in a hover popover instead of a cut-off tooltip.

## [0.22.2] - 2026-10-22

### Fixed
- A terminal running a full-screen app such as Claude Code or vim no longer goes blank when its pane is reconnected; the app redraws its screen.

## [0.22.1] - 2026-10-22

### Fixed
- Clair no longer blocks a macOS update, restart, shutdown or logout with its quit confirmation; it quits right away and restores your workspace on the next launch.

## [0.22.0] - 2026-10-22

### Added

- Past agent chats can be filtered by title, directory, prompts and last reply.

### Fixed

- ⌘= and ⌘- now change the font size in every terminal pane, not just the focused one.
- Splitting, closing or moving a terminal pane no longer loses its scrollback.

## [0.21.0] - 2026-10-22

### Added

- Project search results can be shown as a folder tree; folders and files fold, arrow keys move between visible hits, and the choice is remembered.
- The status bar shows the selection size, line endings (with whole-file LF/CRLF conversion), encoding and the number of uncommitted changes; branch, sync, language, session and version items open richer popovers.
- Clicking the editor breadcrumb copies the file's relative path and confirms with a toast.
- `.drawio` files open in an embedded draw.io pane.
- The Finder sorts by name, date modified, size or kind, shows each item's modified date, keeps favorites in the sidebar and starts its path bar at `/`.

### Changed

- The sidebar can be dragged all the way closed; dragging it under a small width hides it like ⌘B and reopening restores its previous width.

### Fixed

- The footer branch button's hover highlight fills the bar height like the other items.

## [0.20.0] - 2026-10-20

### Changed

- When the editor jumps to a line that is off screen, it lands about a third of the way down instead of at the very edge; a line already comfortably on screen no longer scrolls.
- The `clair` command takes commands as subcommands, such as `clair project open path=.` and `clair help project`. The dotted form (`clair project.open`) still works.

### Fixed

- The hover popup renders the language server's Markdown instead of showing raw code fences.
- Hovering, double-clicking, ⌘D and ⌘-click on a member such as `e.cfg.Retrieve` now target the member under the pointer, not the whole chain.
- Diagnostic messages are shown in the hover popup; before, the popup hid them.
- Saving a file no longer makes the editor flicker.

## [0.19.1] - 2026-10-20

### Added

- The file browser's first column lists your favorites: pin folders and files with "Add to Favorites" in a row's menu or by dropping them on it, and remove them from a pin's menu. A favorite folder opens there; a favorite file opens its folder with it selected; a favorite that no longer exists stays dimmed until removed.

## [0.19.0] - 2026-10-20

### Added

- Project search results can be viewed as a folder tree.
- Clicking the breadcrumb above the editor copies the file's path and shows a toast.
- Status bar: shows how many characters and lines are selected, the file's line endings (click to convert the whole file) and the number of uncommitted changes (click to open the Changes panel). Hovering the branch, sync, encoding and session items shows more detail.

### Changed

- The sidebar can be dragged all the way down; below 20pt it closes, like ⌘B.

### Fixed

- The hover highlight on the footer's branch button now fills the bar's height like the other items.

## [0.18.0] - 2026-10-20

### Added

- A Finder-style file browser opens any folder as an editor tab in column view (⌥⌘B), with its own sidebar panel listing Project folders, home, Desktop, Documents, Downloads and open browsers. Text files open in Clair, others in their default app or one you pick; ⌘C/⌘V copy and paste files (shared with the macOS Finder) and ⌘⌫ moves them to the Trash after asking.
- Dropping a file on a Clair terminal — from the macOS Finder, the explorer, the file browser or a titlebar tab — types its shell-escaped path without pressing Return.
- Agents can read the file browser's selection, reveal a file, and propose creating, moving, renaming or trashing files in a folder; the proposal opens as a tab where you pick which to apply or reject it. Send to Agent passes a multi-selection as paths.

### Fixed

- The home screen no longer sits beside other panes: closing the last file next to a terminal leaves just the terminal, opening a terminal from the home screen replaces it, and closing the last pane returns to the home screen.

## [0.17.1] - 2026-10-16

### Added

- Clicking a line number in the editor selects that whole line (with the lines a fold on it hides); dragging selects whole lines, and ⌘-click adds to the selection.

## [0.17.0] - 2026-10-16

### Added

- ⌘N (File ▸ New File…) asks for a name and creates a new file next to the active one, or at the Project root, and opens it.
- The editor and the diff and review views underline characters that look identical to others or are invisible — control characters, zero-width and bidi characters, look-alike spaces and symbols, and Cyrillic, Greek or full-width letters mixed into ASCII words. In the editor, hovering one shows its code point and name.

### Removed

- File ▸ New Window and its ⌘N shortcut.

### Fixed

- Format on save with the built-in formatter no longer moves the caret to the end of the file or jumps the scroll position.

## [0.16.0] - 2026-10-14

### Added

- The editor scrolls past the end of the file, so the last line can reach the top of the view.

### Fixed

- Saving a file (including format on save) keeps the editor's scroll position instead of jumping to the first line.

## [0.15.1] - 2026-10-14

### Added

- "Open in Browser" in the Explorer's file context menu.

### Changed

- ⌘= and ⌘- change the terminal font size together with the editor's.
- The review screen lists the reviewed files as a folding tree with comment counts and shows the selected file with the editor's font and syntax colours. "Send to" is a floating button at the bottom right, and only your own open comments are sent.
- Click a line on the review screen to comment on it; a "+" button under the line reopens the comment field.

### Fixed

- Sending a review to an agent starts it interactively, so you can watch it work and it stays open afterwards, instead of a blank terminal that ended with "process exited".

## [0.15.0] - 2026-10-13

### Changed

- "Review This File", "Review This Folder" and "Review This Project" now open a review screen where you can comment on any line of every file in scope, then pick an agent (Claude Code, Codex or OpenCode) to send the comments to. The comments are saved as a JSON file in the project and the agent is asked to address each one.

## [0.14.1] - 2026-10-13

### Changed

- The status bar's AI usage and Clair CPU/memory meters are larger and easier to read.
- Status bar items respond to hover and clicks across the bar's full height, not only on their text.

## [0.14.0] - 2026-10-13

### Added

- "Investigate Last Crash" gathers recent crash reports, swallowed errors and logs into one report and hands it to an agent.

### Changed

- The command palette's selection glides between rows and the list resizes smoothly as you type.
- Settings' usage card shows hourly bars and a weekday × hour heatmap instead of circles.

### Fixed

- Opening a new terminal (split, Project switch) no longer crashes Clair.
- Messages sent from the concierge chat are submitted instead of left as a newline, and the draft survives leaving the chat.
- Closing and reopening the window keeps unsaved editor buffers and preview bindings.
- Context menu submenus open beside the menu instead of under its rows.

## [0.13.0] - 2026-10-11

### Added

- ⌘F searches the focused pane: the editor gets a find & replace bar (case and regex toggles, ⌥⌘F for replace), and a terminal searches its scrollback.
- ⌘-click a file path in the terminal to open it in the editor.
- The Agents list groups running agents by Project.
- Agents show when they are working, blocked on a question, or done, reported by their own hooks; install the Claude Code hooks from Settings > Integrations.
- Agent panes reopen their last conversation after a restart when their shell is gone.
- The Explorer shows gitignored files dimmed instead of hiding them.
- Clair RC: a separate app built from the latest main, for trying changes before a release.

### Changed

- History chats open as editor tabs beside your files and follow the editor font size.
- Inactive project groups fold from their chip, and Ctrl+Tab skips folded groups.

### Fixed

- `clair open --wait` no longer prints JSON into the terminal when used as `$VISUAL`.
- Text typed with an IME at the start of a line keeps its color.
- Deleted files are tinted red in Source Control.

## [0.12.0] - 2026-10-07

### Added

- Zoom the editor font with ⌘= and ⌘-, one point at a time between 1 and 100.
- Reload the window with ⌘R.
- User prompts in the history viewer have a copy button.

### Changed

- New app icon showing editor, agent and terminal panes, tuned for Liquid Glass.

### Fixed

- Terminal text no longer shows at double or half size after moving between Retina and non-Retina displays.

## [0.11.0] - 2026-10-06

### Changed

- Settings > Usage is now a dashboard: today and the last 7 days against the previous week, your streak and busiest hour, a one-year activity calendar you can filter by agent, prompts by weekday and hour, and this month against last month (prompts or estimated cost).
- Settings > Usage shows how long you wait for AI replies and how many agents ran at once, today or as a 7-day average by hour.
- Settings > Usage compares a Project's prompts with your own commits over the last 30 days.
- Settings > Usage ranks usage by agent and by model, and lists your costliest sessions of the last 30 days with a Resume button. Models without a known price show as unknown and are kept out of totals.

## [0.10.2] - 2026-10-05

### Changed

- The left navigation rail is a little wider and its icons are larger squares, so they line up with the tabs in the titlebar.

## [0.10.1] - 2026-10-05

### Added

- Open any folder as a Project from File ▸ Open Project… (⌘⇧N); the titlebar "+" uses the same folder picker.
- Settings > Version has a Changelog row that opens the changelog in your browser.
- `clair project.list` and `clair agent.list` show the project and agent names and keys other commands take, `clair debug.status` reports the live debug session, and `clair help` lists every command with its arguments and risk.

### Fixed

- Claude Code now finishes connecting to Clair as its IDE instead of hanging on "connecting…".
- `agent.*` and `debug.*` commands now work from Clair terminals, and relative paths in commands such as `project.open` resolve against the terminal's directory.
- Cmd+W closes the open Agents history chat first instead of closing a pane or quitting.
- Dragging a pane by its header handle works again when no editor is open.

## [0.9.0] - 2026-10-04

### Added

- Claude Code can connect to Clair as its IDE: it opens files, reads your selection, open editors and diagnostics, and shows proposed edits as a diff you accept or reject.
- Settings can install Clair as Claude Code's Ctrl+G editor, and `clair open --wait` blocks until the file's tab closes.
- Hand work to the agent: "Fix with Agent" in quick fixes, send the selection or a file reference to the running agent, and paste a terminal selection into it.
- Agents can read diagnostics and post review comments and multi-line suggestions on your files.
- Language-server hover, parameter hints, rename (F2), quick fixes (⌘.), formatting (including format on save), Go to Symbol in File (⌘⇧O) and Show Problems (⌘⇧M), with servers for many more languages.
- Syntax highlighting for HTML, YAML, CSS, TOML and C.
- A conflict bar for conflicted files: take ours, theirs or both per block, step between blocks, and mark resolved.
- Stage or unstage a single change block from the diff.
- Merge the base branch into a worktree to resolve conflicts there.
- Open or create AGENTS.md and CLAUDE.md instruction files from commands.
- Tab cycling moves across project groups and switches project.

### Fixed

- Conflicts in files with CRLF line endings are now detected.
- Tab cycling and open tabs survive switching between projects that were not yet scanned.
- A single pane no longer sends duplicate agent notifications.

### Added

- Agents can read the editor's diagnostics (`editor.diagnostics`) and review comments (`review.threads`) through MCP or the `clair` command.
- Agents can post review comments (`review.comment`) and change suggestions (`review.suggest`) that show on the diff; suggestions can span several lines and carry a reason.
- "Review this file / Project" asks the agent to post its findings as review comments; Claude Code runs it with only those Clair commands allowed.
- Hover information: rest the pointer on a word (or run Show Hover) to see the language server's description.
- Parameter hints while typing a call.
- Rename Symbol (F2) across the workspace, and Quick Fix (⌘.) for the language server's code actions.
- Format Document uses the language server, and format on save works for every language whose server formats.
- Go to Symbol in File (⌘⇧O) and Show Problems (⌘⇧M).
- Completions expand snippets and apply auto-imports in the same undo step.
- Language servers for C, Ruby, Java, PHP, Terraform, shell, JSON, HTML, CSS, YAML, TOML and Markdown, used when installed.
- Merge conflicts: a conflicted file's editor shows a conflict bar to take the current, incoming or both sides block by block, step between conflicts, ask the agent to resolve them, and mark the file resolved.
- Stage or unstage a single change block from the diff.
- Merge Base Branch brings the base into a managed worktree whose adoption conflicted.
- "Fix with Agent" in the quick-fix list, Send Selection to Agent, and Ask Agent About Terminal Selection.
- Edit AGENTS.md / CLAUDE.md (Project or user) from the command palette; missing files start from a template.
- Claude Code started in a Clair terminal connects to Clair as its IDE: it sees your selection, open files and diagnostics, and its proposed edits open as a diff tab you accept or reject. ⌥⌘K sends the selection to Claude Code.

### Fixed

- Cycling tabs works before any Project is registered, and switching away from a Project before its file tree loaded no longer closes its tabs on return.

## [0.8.2] - 2026-10-01

### Added

- The editor breadcrumb menu can copy a file's full or relative path.

## [0.8.1] - 2026-10-01

### Added

- The status bar shows the app version at its right end.
- Help > Changelog opens the changelog on GitHub.

### Fixed

- Updates no longer fail with "Bad file descriptor" after Clair has been running for a while; background git calls leaked a file handle each.
- Source Control shows a loading or could-not-load message instead of "No changes" while git status is pending or has failed.
- Source Control no longer claims the working tree is clean when it has not checked.
- A changed submodule shows its file diffs instead of its commit pointer.

## [0.8.0] - 2026-10-01

### Added

- Reorder Projects by dragging their chip in the titlebar.
- Image files open read-only in an editor tab instead of showing an encoding error.
- The empty editor's home-screen shortcuts run their command on click and highlight on hover; a command that opens a new pane replaces the empty editor.
- ⌘W closes the empty editor when other panes sit beside it, or quits Clair (with the usual confirmation) when it is the only pane.
- History chats fold an agent's progress narration and thinking into collapsed rows, showing only the final reply.
- Clair can report crashes, terminal disconnects and failed updates as GitHub issues through your `gh` login (Stable builds only, at most once a day).

### Fixed

- Switching projects no longer shows the previous project's shell in a terminal pane.
- Dragging a titlebar tab or Project chip no longer moves the window.
- The CPU meter shows Clair's share of all cores (0–100%) instead of summed per-core percentages.
- `clair attach` survives a slow daemon response instead of disconnecting.
- Update downloads are retried and failures name the HTTP status.

## [0.7.2] - 2026-09-30

### Fixed

- The app icon no longer shows a stray vertical line beside the prompt chevron.

## [0.7.1] - 2026-09-30

0.6.0 and 0.7.0 were tagged but never published, so this is the first release that ships their changes. The 0.6.0 changes are in the [full changelog](https://github.com/Diwamoto/clair/blob/main/CHANGELOG.md).

### Added

- **Concierge**: each Project has a concierge agent in the activity bar. Chat with it in a GUI chat view; sending a message starts it, and agents it launches show as links to their own panes.
- **Language**: switch the app between English (default) and Japanese in Settings > General.
- **Notification settings**: choose whether bells and exits notify you, whether notifications show while Clair is in front and whether they play a sound, and send a test notification.
- **Resource meter**: hover the status bar to see Clair's CPU and memory with history sparklines and the top processes, labeled with their terminal, project and running command.
- **Home screen**: a Project opens on a single editor, and a home screen with shortcuts shows when no file or pane is open.
- **Terminal links**: Cmd-hover underlines links and Cmd-click opens http(s) links in the browser.
- **Compare With…** in the command palette compares the active file with a picked file, recent files first.
- **Open Recent…** in the command palette reopens recently opened files.
- **Chat history**: past chats are grouped by date and project and paged by ten; resume a chat from any registered Project, or copy its resume command.

### Changed

- Command palette commands have English names, with the Japanese title shown beside them; search matches either.
- Menu bar titles are in English, and Clair's commands are spread across the File, Edit, View, Go and Pane menus.
- The agent sidebar shows the session title first with repo and branch below, provider avatars for live sessions, and a bell badge while an agent is waiting.

### Fixed

- The Git view now updates the branch and ahead/behind after a branch switch or fetch.
- Closed panes no longer leave their shells running, which could make `clair attach` fail with a timeout.
- Chat history no longer drops rows for projects that appear on several days.
- Leaving the concierge returns the sidebar to the file tree.

## [0.6.0] - 2026-09-29

### Added

- **Split editors**: close a split editor on its own with Cmd-W or the close button in its breadcrumb; splits of the same file stay in sync, including syntax highlighting.
- **Compare files**: pick a file as the compare base from the File menu, then compare another file against it in a diff tab.
- **Chat history**: resume a past chat in a new terminal from the chat view.
- **JSON formatting**: format the active JSON file (⌃⌥F or ⌘K), and "format on save" now works for JSON.
- **Restart commands**: restart the current window or the whole app from the command palette.
- **More agents**: Gemini CLI, Cursor CLI, GitHub Copilot CLI and Aider can be chosen as the default agent.

### Changed

- The app icon now uses the macOS Liquid Glass style.
- HTML preview loads relative JS and CSS files from the previewed file's folder.
- Preview panes no longer dim when another pane has focus.

### Fixed

- Files inside git submodules now appear in the project tree.
- Opening a file from Finder no longer creates two windows.
- macOS notifications now work in release builds.
- Installing updates is more reliable.

## [0.5.0] - 2026-09-29

### Added

- **HTML preview**: open interactive HTML files beside the editor, including files generated by agents with `clair preview`.
- **Agent integration**: agents can read the active editor's file and selection, and open files within an already open Project.

### Fixed

- **Explorer**: the project tree now shows all eligible files instead of stopping after a fixed number.

## [0.4.0] - 2026-09-29

### Added

- **Markdown preview**: Mermaid flowcharts and sequence diagrams render directly in Clair, with zoom and drag-to-pan controls.
- **Settings**: choose editor and terminal fonts and sizes, toggle editor line numbers, and set the terminal cursor shape and blink.
- **Editor**: matching brackets are coloured by nesting depth; unmatched brackets are highlighted.
- **Source Control**: discard a file's staged or unstaged changes from its row or context menu, with confirmation.
- **Updates**: an available update appears in a popup at the bottom right of the window.
- **Crash reports**: after a crash, Clair offers a prefilled GitHub issue on the next launch.

### Fixed

- **Settings**: Esc closes the sheet, typing no longer reaches the covered editor, and the closing transition stays visible.
- **Editor**: JSON and Terraform highlighting now matches the intended Atom One Dark colours.
- **Source Control**: row buttons remain clickable when the row also opens a diff.
- **Approvals**: simultaneous `clair` calls can each receive an approval card without timing out behind another request.

## [0.3.0] - 2026-09-28

### Added

- **Files**: Clair registers as a text editor; opening a file from Finder or `clair open` adds it as the last tab of the active Project.
- **Editor**: a dedicated breakpoint column with a hover preview.
- **Debug**: clicking a breakpoint in the list jumps to and selects its line; its red dot removes it.
- **Tabs**: reopen closed tabs with Cmd-Shift-T.
- **Command palette**: change every setting, and install or uninstall the `clair` command and skill.
- **Settings**: configurable extension-to-language mapping, edited as a list.

### Changed

- **Terminal**: terminals stay alive when switching Projects.
- **Editor**: the pointer is an arrow over the gutter and an I-beam only over text.
- **Settings**: the usage pane no longer shows cost footnotes.

### Fixed

- **Explorer**: folders stay closed unless you opened them.
- **Editor**: Terraform comments are colored correctly.
- **CLI**: `clair open` from a Clair terminal no longer asks for approval and brings Clair to the front.

## [0.2.1] - 2026-09-28

### Changed

- **Status bar**: the quota meter is shown by default; the settings toggle now hides it.
- **Panes**: the pane header title is inset from the left edge.

### Removed

- **Settings**: the update channel card.

### Fixed

- **Window**: traffic lights are laid out correctly for a window that is already focused at launch.
- **Usage**: hover moves freely across the activity grid, and totals are kept between openings.

## [0.2.0] - 2026-09-28

### Added

- **Editor**: CSV/TSV files open as an editable, spreadsheet-like table; Markdown files get preview and table-editor buttons.
- **Appearance**: dark and light colour schemes across chrome, editor and terminal, and language logos as file icons in the tree, tabs, search, quick open and review.
- **Explorer and changes**: changed files and folders are coloured, with a status letter on files and a dot on folders; rows are larger.
- **Diffs**: side-by-side diff view (remembered app-wide), unchanged lines beyond three of context are folded, and a commit shows every file diff stacked with pinned file headers.
- **Commit graph and diffs** open as reorderable titlebar tabs; the commit graph opens maximized.
- **Tab groups**: context menu to change colour (with a full colour picker), rename, move, close and add folders; new projects get a random colour.
- **Branches**: branch switcher opens as a centred palette that can also create branches.
- **Past chats**: redesigned like a chat app and grouped by repository.
- **Usage**: recent totals with a per-day breakdown by provider.
- **Keyboard**: Cmd+Shift+P opens the command palette, Cmd+B toggles the sidebar, Ctrl-Tab / Ctrl-Shift-Tab cycle titlebar tabs.
- **Terminal**: each pane shows its title at the top-left; untitled terminals are labelled "Terminal".
- The sidebar width is draggable and remembered; any activity-bar button reopens a hidden sidebar.
- Each preview pane stays bound to the file it was opened for.

### Changed

- Past chats load faster.
- Settings typography is tighter.
- Agent menu items read "Send to Agent".

### Fixed

- Split diffs: long lines no longer overlap, both halves scroll sideways together, and the divider stays centred.
- The explorer rescans after commits made in the terminal, watches newly added folders, and no longer hides folders behind ignored caches; deleted files are hidden while their folders stay red.
- A terminal whose background daemon died restarts on attach and redraws correctly after a resize.
- Dragging a titlebar tab no longer moves the window.
- Command-Return inserts a newline in the commit message box, which is now a proper multi-line field.
- Palette and search selections stay scrolled into view.
- Various alignment and sizing fixes in the explorer, change tree, status bar, diff view and commit graph.

## [0.1.0] - 2026-09-26

First public release of Clair, a native macOS workbench for coding with AI agents.

### Added

- **Editor**: native text editor with multi-cursor, word/line motions, undo/redo, literal and regex search and replace, IME and accessibility support.
- **Syntax and language features**: tree-sitter highlighting (Swift, Go, TypeScript/JavaScript, Python, JSON, Markdown, Rust, shell, Ruby, Java, PHP, Terraform) in Atom One Dark, language-server diagnostics, go to definition with back/forward history, code folding and soft wrap.
- **Markdown preview**: live preview pane next to the editor.
- **Terminal**: Ghostty-powered terminal in panes and titlebar tabs; shells keep running in a background daemon, so closing a window or updating the app reattaches the same session.
- **AI agents**: launch profiles for Claude Code, Codex and OpenCode, an agent session list, past chat history grouped by day and project, and agents that can fan out child agents through the `clair` CLI.
- **Review**: AI review of a file, folder or Project from the explorer, review threads on diff lines, and sending open threads back to an agent as a prompt.
- **Git**: Source Control sidebar with stage, commit, branch switch, pull and push, managed worktrees, a commit graph, inline blame for the selected line, and diffs in the diff editor.
- **Explorer**: Project file tree with new file/folder, rename and delete, quick open and project-wide search and replace.
- **Approvals and notifications**: in-window approval cards for agent tool calls (MCP), notification history with badges and mute, and agent bell/OSC notifications.
- **Status bar**: branch, agent state, and Claude Code / Codex / OpenCode usage windows.
- **Commands**: command palette, assignable shortcuts, and the `clair` command (`clair open path:line`), installable from Settings.
- **Local history**: preview and restore earlier versions of a file.
- **Mobile companion (preview)**: iOS app that pairs with the Mac to follow agent conversations, review diffs and attach to terminal sessions.
- **Updates**: installed apps check for signed updates and install them on restart.

[Unreleased]: https://github.com/Diwamoto/clair/compare/v0.105.0...HEAD
[0.105.0]: https://github.com/Diwamoto/clair/compare/v0.104.0...v0.105.0
[0.104.0]: https://github.com/Diwamoto/clair/compare/v0.103.0...v0.104.0
[0.103.0]: https://github.com/Diwamoto/clair/compare/v0.102.0...v0.103.0
[0.102.0]: https://github.com/Diwamoto/clair/compare/v0.101.0...v0.102.0
[0.101.0]: https://github.com/Diwamoto/clair/compare/v0.100.0...v0.101.0
[0.100.0]: https://github.com/Diwamoto/clair/compare/v0.99.0...v0.100.0
[0.99.0]: https://github.com/Diwamoto/clair/compare/v0.98.0...v0.99.0
[0.98.0]: https://github.com/Diwamoto/clair/compare/v0.97.0...v0.98.0
[0.97.0]: https://github.com/Diwamoto/clair/compare/v0.96.0...v0.97.0
[0.96.0]: https://github.com/Diwamoto/clair/compare/v0.95.0...v0.96.0
[0.95.0]: https://github.com/Diwamoto/clair/compare/v0.94.1...v0.95.0
[0.94.1]: https://github.com/Diwamoto/clair/compare/v0.94.0...v0.94.1
[0.94.0]: https://github.com/Diwamoto/clair/compare/v0.93.1...v0.94.0
[0.93.1]: https://github.com/Diwamoto/clair/compare/v0.93.0...v0.93.1
[0.93.0]: https://github.com/Diwamoto/clair/compare/v0.92.0...v0.93.0
[0.92.0]: https://github.com/Diwamoto/clair/compare/v0.91.1...v0.92.0
[0.91.1]: https://github.com/Diwamoto/clair/compare/v0.91.0...v0.91.1
[0.91.0]: https://github.com/Diwamoto/clair/compare/v0.90.0...v0.91.0
[0.90.0]: https://github.com/Diwamoto/clair/compare/v0.89.3...v0.90.0
[0.89.3]: https://github.com/Diwamoto/clair/compare/v0.89.2...v0.89.3
[0.89.2]: https://github.com/Diwamoto/clair/compare/v0.89.1...v0.89.2
[0.89.1]: https://github.com/Diwamoto/clair/compare/v0.89.0...v0.89.1
[0.89.0]: https://github.com/Diwamoto/clair/compare/v0.88.2...v0.89.0
[0.88.2]: https://github.com/Diwamoto/clair/compare/v0.88.1...v0.88.2
[0.88.1]: https://github.com/Diwamoto/clair/compare/v0.88.0...v0.88.1
[0.88.0]: https://github.com/Diwamoto/clair/compare/v0.87.0...v0.88.0
[0.87.0]: https://github.com/Diwamoto/clair/compare/v0.86.0...v0.87.0
[0.86.0]: https://github.com/Diwamoto/clair/compare/v0.85.0...v0.86.0
[0.85.0]: https://github.com/Diwamoto/clair/compare/v0.83.0...v0.85.0
[0.83.0]: https://github.com/Diwamoto/clair/compare/v0.82.2...v0.83.0
[0.82.2]: https://github.com/Diwamoto/clair/compare/v0.82.1...v0.82.2
[0.82.1]: https://github.com/Diwamoto/clair/compare/v0.82.0...v0.82.1
[0.82.0]: https://github.com/Diwamoto/clair/compare/v0.81.0...v0.82.0
[0.81.0]: https://github.com/Diwamoto/clair/compare/v0.80.0...v0.81.0
[0.80.0]: https://github.com/Diwamoto/clair/compare/v0.78.0...v0.80.0
[0.78.0]: https://github.com/Diwamoto/clair/compare/v0.77.0...v0.78.0
[0.77.0]: https://github.com/Diwamoto/clair/compare/v0.76.0...v0.77.0
[0.76.0]: https://github.com/Diwamoto/clair/compare/v0.75.0...v0.76.0
[0.75.0]: https://github.com/Diwamoto/clair/compare/v0.74.0...v0.75.0
[0.74.0]: https://github.com/Diwamoto/clair/compare/v0.73.0...v0.74.0
[0.73.0]: https://github.com/Diwamoto/clair/compare/v0.72.0...v0.73.0
[0.72.0]: https://github.com/Diwamoto/clair/compare/v0.71.0...v0.72.0
[0.71.0]: https://github.com/Diwamoto/clair/compare/v0.70.0...v0.71.0
[0.70.0]: https://github.com/Diwamoto/clair/compare/v0.69.0...v0.70.0
[0.69.0]: https://github.com/Diwamoto/clair/compare/v0.68.1...v0.69.0
[0.68.1]: https://github.com/Diwamoto/clair/compare/v0.68.0...v0.68.1
[0.68.0]: https://github.com/Diwamoto/clair/compare/v0.67.0...v0.68.0
[0.67.0]: https://github.com/Diwamoto/clair/compare/v0.66.0...v0.67.0
[0.66.0]: https://github.com/Diwamoto/clair/compare/v0.65.2...v0.66.0
[0.65.2]: https://github.com/Diwamoto/clair/compare/v0.65.1...v0.65.2
[0.65.1]: https://github.com/Diwamoto/clair/compare/v0.65.0...v0.65.1
[0.65.0]: https://github.com/Diwamoto/clair/compare/v0.64.1...v0.65.0
[0.64.1]: https://github.com/Diwamoto/clair/compare/v0.64.0...v0.64.1
[0.64.0]: https://github.com/Diwamoto/clair/compare/v0.63.0...v0.64.0
[0.63.0]: https://github.com/Diwamoto/clair/compare/v0.62.0...v0.63.0
[0.62.0]: https://github.com/Diwamoto/clair/compare/v0.61.1...v0.62.0
[0.61.1]: https://github.com/Diwamoto/clair/compare/v0.61.0...v0.61.1
[0.61.0]: https://github.com/Diwamoto/clair/compare/v0.60.0...v0.61.0
[0.60.0]: https://github.com/Diwamoto/clair/compare/v0.59.1...v0.60.0
[0.59.1]: https://github.com/Diwamoto/clair/compare/v0.59.0...v0.59.1
[0.59.0]: https://github.com/Diwamoto/clair/compare/v0.58.0...v0.59.0
[0.58.0]: https://github.com/Diwamoto/clair/compare/v0.57.1...v0.58.0
[0.57.1]: https://github.com/Diwamoto/clair/compare/v0.57.0...v0.57.1
[0.57.0]: https://github.com/Diwamoto/clair/compare/v0.56.0...v0.57.0
[0.56.0]: https://github.com/Diwamoto/clair/compare/v0.55.0...v0.56.0
[0.55.0]: https://github.com/Diwamoto/clair/compare/v0.54.0...v0.55.0
[0.54.0]: https://github.com/Diwamoto/clair/compare/v0.53.0...v0.54.0
[0.53.0]: https://github.com/Diwamoto/clair/compare/v0.52.0...v0.53.0
[0.52.0]: https://github.com/Diwamoto/clair/compare/v0.51.0...v0.52.0
[0.51.0]: https://github.com/Diwamoto/clair/compare/v0.50.0...v0.51.0
[0.50.0]: https://github.com/Diwamoto/clair/compare/v0.49.0...v0.50.0
[0.49.0]: https://github.com/Diwamoto/clair/compare/v0.48.0...v0.49.0
[0.48.0]: https://github.com/Diwamoto/clair/compare/v0.47.0...v0.48.0
[0.47.0]: https://github.com/Diwamoto/clair/compare/v0.46.0...v0.47.0
[0.46.0]: https://github.com/Diwamoto/clair/compare/v0.45.0...v0.46.0
[0.45.0]: https://github.com/Diwamoto/clair/compare/v0.44.0...v0.45.0
[0.44.0]: https://github.com/Diwamoto/clair/compare/v0.43.0...v0.44.0
[0.43.0]: https://github.com/Diwamoto/clair/compare/v0.42.0...v0.43.0
[0.42.0]: https://github.com/Diwamoto/clair/compare/v0.41.2...v0.42.0
[0.41.2]: https://github.com/Diwamoto/clair/compare/v0.41.1...v0.41.2
[0.41.1]: https://github.com/Diwamoto/clair/compare/v0.41.0...v0.41.1
[0.41.0]: https://github.com/Diwamoto/clair/compare/v0.40.0...v0.41.0
[0.40.0]: https://github.com/Diwamoto/clair/compare/v0.39.0...v0.40.0
[0.39.0]: https://github.com/Diwamoto/clair/compare/v0.38.1...v0.39.0
[0.38.1]: https://github.com/Diwamoto/clair/compare/v0.38.0...v0.38.1
[0.38.0]: https://github.com/Diwamoto/clair/compare/v0.37.1...v0.38.0
[0.37.1]: https://github.com/Diwamoto/clair/compare/v0.37.0...v0.37.1
[0.37.0]: https://github.com/Diwamoto/clair/compare/v0.36.2...v0.37.0
[0.36.2]: https://github.com/Diwamoto/clair/compare/v0.36.1...v0.36.2
[0.36.1]: https://github.com/Diwamoto/clair/compare/v0.36.0...v0.36.1
[0.36.0]: https://github.com/Diwamoto/clair/compare/v0.35.0...v0.36.0
[0.35.0]: https://github.com/Diwamoto/clair/compare/v0.34.0...v0.35.0
[0.34.0]: https://github.com/Diwamoto/clair/compare/v0.33.0...v0.34.0
[0.33.0]: https://github.com/Diwamoto/clair/compare/v0.32.2...v0.33.0
[0.32.2]: https://github.com/Diwamoto/clair/compare/v0.32.1...v0.32.2
[0.32.1]: https://github.com/Diwamoto/clair/compare/v0.32.0...v0.32.1
[0.32.0]: https://github.com/Diwamoto/clair/compare/v0.31.1...v0.32.0
[0.31.1]: https://github.com/Diwamoto/clair/compare/v0.31.0...v0.31.1
[0.31.0]: https://github.com/Diwamoto/clair/compare/v0.30.0...v0.31.0
[0.30.0]: https://github.com/Diwamoto/clair/compare/v0.29.0...v0.30.0
[0.29.0]: https://github.com/Diwamoto/clair/compare/v0.28.0...v0.29.0
[0.28.0]: https://github.com/Diwamoto/clair/compare/v0.27.0...v0.28.0
[0.27.0]: https://github.com/Diwamoto/clair/compare/v0.26.1...v0.27.0
[0.26.1]: https://github.com/Diwamoto/clair/compare/v0.26.0...v0.26.1
[0.26.0]: https://github.com/Diwamoto/clair/compare/v0.25.0...v0.26.0
[0.25.0]: https://github.com/Diwamoto/clair/compare/v0.24.0...v0.25.0
[0.24.0]: https://github.com/Diwamoto/clair/compare/v0.23.0...v0.24.0
[0.23.0]: https://github.com/Diwamoto/clair/compare/v0.22.2...v0.23.0
[0.22.2]: https://github.com/Diwamoto/clair/compare/v0.22.1...v0.22.2
[0.22.1]: https://github.com/Diwamoto/clair/compare/v0.22.0...v0.22.1
[0.22.0]: https://github.com/Diwamoto/clair/compare/v0.21.0...v0.22.0
[0.21.0]: https://github.com/Diwamoto/clair/compare/v0.20.0...v0.21.0
[0.20.0]: https://github.com/Diwamoto/clair/compare/v0.19.1...v0.20.0
[0.19.1]: https://github.com/Diwamoto/clair/compare/v0.19.0...v0.19.1
[0.19.0]: https://github.com/Diwamoto/clair/compare/v0.18.0...v0.19.0
[0.18.0]: https://github.com/Diwamoto/clair/compare/v0.17.1...v0.18.0
[0.17.1]: https://github.com/Diwamoto/clair/compare/v0.17.0...v0.17.1
[0.17.0]: https://github.com/Diwamoto/clair/compare/v0.16.0...v0.17.0
[0.16.0]: https://github.com/Diwamoto/clair/compare/v0.15.1...v0.16.0
[0.15.1]: https://github.com/Diwamoto/clair/compare/v0.15.0...v0.15.1
[0.15.0]: https://github.com/Diwamoto/clair/compare/v0.14.1...v0.15.0
[0.14.1]: https://github.com/Diwamoto/clair/compare/v0.14.0...v0.14.1
[0.14.0]: https://github.com/Diwamoto/clair/compare/v0.13.0...v0.14.0
[0.13.0]: https://github.com/Diwamoto/clair/compare/v0.12.0...v0.13.0
[0.12.0]: https://github.com/Diwamoto/clair/compare/v0.11.0...v0.12.0
[0.11.0]: https://github.com/Diwamoto/clair/compare/v0.10.2...v0.11.0
[0.10.2]: https://github.com/Diwamoto/clair/compare/v0.10.1...v0.10.2
[0.10.1]: https://github.com/Diwamoto/clair/compare/v0.9.0...v0.10.1
[0.9.0]: https://github.com/Diwamoto/clair/compare/v0.8.2...v0.9.0
[0.8.2]: https://github.com/Diwamoto/clair/compare/v0.8.1...v0.8.2
[0.8.1]: https://github.com/Diwamoto/clair/compare/v0.8.0...v0.8.1
[0.8.0]: https://github.com/Diwamoto/clair/compare/v0.7.2...v0.8.0
[0.7.2]: https://github.com/Diwamoto/clair/compare/v0.7.1...v0.7.2
[0.7.1]: https://github.com/Diwamoto/clair/compare/v0.6.0...v0.7.1
[0.6.0]: https://github.com/Diwamoto/clair/compare/v0.5.0...v0.6.0
[0.5.0]: https://github.com/Diwamoto/clair/compare/v0.4.0...v0.5.0
[0.4.0]: https://github.com/Diwamoto/clair/compare/v0.3.0...v0.4.0
[0.3.0]: https://github.com/Diwamoto/clair/compare/v0.2.1...v0.3.0
[0.2.1]: https://github.com/Diwamoto/clair/compare/v0.2.0...v0.2.1
[0.2.0]: https://github.com/Diwamoto/clair/compare/v0.1.0...v0.2.0
[0.1.0]: https://github.com/Diwamoto/clair/releases/tag/v0.1.0
