# Changelog

All notable changes to Forel are documented here. Format loosely follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

## [Unreleased]

### Added

- Ask AI (toolbar of the rules list, or the rule editor's footer): describe what you want in plain words and the AI writes the rule from what Forel can do, showing it as a flow — the folder, the checks, the steps — before you add it to the folder; it opens in the editor, disabled, for you to check, test and turn on. In the Explain tab the AI explains a rule in plain words — when it runs, what it checks, what it does, what to watch out for — as a step-by-step walkthrough, and you can ask follow-up questions in either tab. Settings ▸ AI explains what is sent to the service.
- Text conditions (Name, File path, Finder comment, Spotlight, download metadata, and Contents with a regex) have an “Ignore case” option: with it on, CleanShot, cleanshot and CLEANSHOT all match, without writing a regex. Existing rules keep comparing case-sensitively until the option is turned on.

### Changed

- Forel now checks whether a new version can run on this Mac before offering it to install, so a release that needs a newer macOS never replaces the version you have. Settings says so when you choose Check Now.
- Forel now requires macOS 26 Tahoe or later.
- Forel's interface now uses the macOS fonts and colours throughout, so it follows the system appearance, accent colour and Increase Contrast setting. The accent colour setting defaults to System; the eight presets remain available.
- The main window now has a native macOS sidebar and toolbar. Activity and the watched folders live in the sidebar — drag to reorder, right-click to turn watching on or off, show in Finder or remove, and Add Folder… sits at the end of the list — while a folder's actions (New Rule, Run Now, Dry Run, Organize, Import/Export) and the rule filter are in the window toolbar. The window title shows the selected folder, Forel reopens on the folder you last selected, and View ▸ Show Sidebar (⌃⌘S) hides the sidebar.
- New Rule has a keyboard shortcut (⌘N), and a folder whose watching is turned off is dimmed in the sidebar and says so above its rules, with a button to turn it back on.
- A folder's rules are now a native macOS table in execution order — On, #, Name, If, Then, Runs — with an inspector on the right (toolbar button or ⌥⌘I) showing the selected rule's conditions, actions, scope and recent results. Double-click a rule, press Return or ⌘O to edit it; select several with ⌘ or ⇧ to enable, disable, duplicate or delete them together from the Actions menu or by right-clicking; Move Up and Move Down (⌃⌘↑ / ⌃⌘↓) change the execution order. The rule cards, the list/table switch and Select mode are gone.
- Activity is a native list. Action History groups what the rules did by run — Undo in each row, Undo Batch in a group's header when several of its actions can be undone together — and the Event Log lists what the watcher saw. The Action History / Event Log switch, the folder filter and Explain a File… and Clear History… are in the window toolbar, the filter is the toolbar search field and the window subtitle shows how many actions are recorded. Right-click an action to undo it, show the file in Finder or copy its path.
- The rule editor is a native grouped form in a resizable sheet: Basics (name, match, and — in Advanced — scope and sharing), Conditions and Actions, each with an Add row at the end, and Test results as their own section that scrolls into view. Conditions read left to right like a Finder rule — attribute, operator, value — in pop-up buttons with the kinds grouped by section; the Simple / Advanced switch and View as JSON sit in the sheet's header. Save, Cancel and Test stay in the sheet's footer next to the rule's on/off switch.

### Fixed

- The rule editor is titled “New Rule” when creating a rule and “Edit Rule” only when editing an existing one.
- The rules table's Actions menu offers Enable All / Disable All for the folder again, with or without a selection, and rules can be dragged to a new position in execution order again (Move Up / Move Down stay for a single step).
- Duplicating a rule, or exporting and importing it, keeps the “Ignore case” option of its text conditions.

## [1.4.0] - 2026-11-28

### Added

- Optional local Indra OCR for scanned and mixed PDFs and images in Contents and Document (AI) conditions: install it once with `scripts/setup-indra.sh`; without it, Forel keeps using Apple's on-device OCR.
- PDFs that mix digital and scanned pages are now read in full, not just their digital pages (with Indra OCR, up to 20 pages).
- Dry Run explains why a file's contents couldn't be read (locked PDF, OCR limit, OCR failure) for Document (AI) conditions too.

### Fixed

- Dry Run now says when rules in the folder are turned off and weren't checked, instead of only reporting that no files match.
- Rules started from a template get a translated name, and more labels (watching status, rule on/off, Check Files in Folder, Would run, the folder subtitle) now appear in Portuguese.

### Changed
- Run Now, Dry Run and the folder watcher no longer open a file to read its contents when a cheaper condition of the rule, such as “Extension is pdf”, already rules it out — including when that condition sits in a separate condition group. In large folders with few matching files this makes runs much faster.
- A file's contents are read once per run even when several rules (or a rule's rename tokens) need them, instead of once for each.
- Videos, archives and other binary files with an unrecognized extension are turned away after reading their first few kilobytes instead of the whole file.
- Check Rules now points out rules that read the contents of every file in the folder (running text recognition on every image) because no condition limits them to a file type, and suggests adding one such as “Extension is pdf”.
- More of Forel appears in Portuguese (Brazil): messages with counts and names, such as rule counts, import and export results, Run Now and Dry Run summaries, Review with AI progress and alert titles.
- Forel now checks for updates only in its own repository (github.com/edgardmello/forel) and has its own app identity, separate from the original project it was forked from. On first launch it copies your rules, history and settings over from the previous version; macOS may ask once more for folder access and Full Disk Access. Versions labelled `-fork` count as the same version without the label, so an older `-fork` build is offered the next release.
- Release builds no longer need an Apple Developer ID: without one they are published ad-hoc signed, with instructions for opening them the first time.
- Clear History now asks for confirmation and says that cleared actions can no longer be undone.
- Forel now appears in the Dock whenever one of its windows is open and leaves the Dock, keeping only the menu bar icon, when you close the window. Reopening it from the menu bar, Finder or Spotlight brings the Dock icon back. The "Show Dock icon" setting was removed.
- `./build.sh` can now pick the release version by itself (`--patch`, `--minor`, `--major` or `--version=`) and can cut the release after a successful build: rename the changelog's Unreleased section to the new version, commit it and create the tag. Release builds also warn about uncommitted changes and list the generated disk images with their sizes.

### Fixed
- AppleScript and JavaScript actions that print a lot no longer stall until their 60-second timeout while Forel is busy with many files.
- A watched folder inside another one (such as `Downloads/_Hoje` inside Downloads) now keeps its files to its own rules everywhere: Run Now, Dry Run, Test, Check Rules, the periodic re-check and reconnecting a disk no longer run the outer folder's rules on them, and a move into the inner folder ends the outer folder's rules for that file. Before, only files arriving while Forel watched were handled this way.
- An upload that stalls or crawls now gives up after an hour instead of holding up the files waiting behind it.
- A rule that moves a file out of its watched folder now ends that folder's rules for the file. Before, the rules below it kept running on the file at its new place, so an image moved to Pictures could still be sorted into a dated folder there, or a screenshot moved to Google Drive could be moved right back. Actions after the move in the same rule still run, and a move into a subfolder the rules look into still continues. Applies to Run Now, Dry Run and automatic runs.
- Review with AI now rejects a proposed rule that gives an action an option Forel doesn't have, or a value of the wrong kind, and says which one and what the action accepts, instead of applying a rule that would quietly ignore it. Quoted true/false and numbers are understood.
- With an Alibaba Coding Plan or Token Plan key (one starting with `sk-sp-`), Generate Code and the model list now explain that these subscription keys only work in the plan's coding tools and point you to a pay-as-you-go key, instead of failing with "Incorrect API key".
- `./build.sh signing-setup` no longer fails with "MAC verification failed during PKCS12 import (wrong password?)" when OpenSSL 3 or a recent LibreSSL is installed.
- Opening Forel now brings its window to the front instead of leaving it behind other apps' windows, including when it was closed the last time Forel quit.
- Sort into subfolder now fills in tokens such as `{year}-{month}-{day}` or a named regex group, in Run Now, Dry Run and automatic runs alike, instead of creating a folder literally named after the token. Display notification fills in tokens in its title and text too.
- Review with AI now tells the AI exactly which tokens Forel has and where they work, and rejects a proposed rule that uses a token Forel doesn't fill in, explaining which one, instead of applying it. It also steers the AI toward conditions that match your goal directly (such as the app a file was downloaded with) and to describe any second rule the goal needs.

### Security
- Upload passwords typed in a destination URL (`user:password@host`) are now kept in your Keychain instead of Forel's database, and existing ones are moved there on launch. They are no longer passed to the upload on its command line, where other apps on the Mac could read them.

### Added
- Folder Flow can now be shown as a diagram: watched folders as boxes in hand-off order, arrows to where their rules send files, dashed for rules that are off and orange for loops. List keeps the detailed view.
- Organize → Folder Flow shows, for every watched folder, where its rules send files: on to another watched folder, somewhere else, or to the Trash, and which folders send files to it. Loops between folders are marked.
- The rule editor has Simple and Advanced views. Simple shows the name, conditions and actions; Advanced adds scope, condition groups, sharing across folders and JSON. A rule that already uses advanced options always shows them.
- A folder with no rules offers Start from a Template: move PDFs to Documents, sort images into monthly folders, collect screenshots, unzip archives, move week-old installers to the Trash, or tag files older than 30 days. The rule opens in the editor turned off, so nothing runs until you save it and turn it on.
- Forel speaks Portuguese (Brazil) when that's your Mac's language: menus, settings, the rule editor's conditions and actions, and most messages. Some messages that include numbers or names are still in English.
- Run Now shows how many items it has checked out of the total, with a Stop button. Stopping keeps what was already done and says how far it got.
- The quick panel shows which file the watcher is working on when one takes more than a few seconds, such as a large upload.
- A folder Forel can't look inside (no permission, or it vanished mid-scan) now appears in the Event Log with the reason, instead of its files being skipped without a word.
- Settings → About → Diagnostics exports a text file for bug reports with versions, watched folders, what the health check sees, recent failures and recent events. Home folder paths are shortened and no file contents or passwords are included.
- The menu bar dot turns yellow, and the quick panel says why with a way to fix it, when something stops Forel from working: a watched folder that can't be found, Full Disk Access turned off, or actions that failed in the last day. You also get one notification for each new problem.
- When Forel wasn't running for a while (it was quit, crashed, or the Mac was off), it now runs your rules on the files that arrived in the meantime when it starts again, and tells you what it did. Files that were already there are left alone.
- Organize → Coming Up in the Next 24 Hours shows which files rules that wait (such as a daily inbox's "Date Added is older than 1 day") will act on within a day, and what they'll do, without changing anything.
- Saving a rule now tells you right away when it gets in the way of another rule, or another rule gets in its way, instead of leaving it for Check Rules.
- A Rules menu in the menu bar: Run Now (⌘R), Dry Run (⇧⌘R), Coming Up, Check Rules, Suggest Order, Set Up Daily Inbox and Pause/Resume Watching (⌥⌘P).
- Rules whose basics and conditions are shared with other folders now show it in the rule list ("also in 2 folders") and the table.
- Review with AI shows where the request goes and about how many tokens it sends before you press Analyze.
- Organize → Check Rules lists what gets in the way between a folder's rules: a rule that matches almost anything above more specific ones, rules that never get their files because a rule above takes them first (Check Files in Folder looks at up to 300 files, without changing them), dated subfolders no rule sorts any further, files handed between watched folders or going around in a circle, the same rule with different actions in several folders, a watched folder that no longer exists, and rules with no conditions or no name. Show Rule jumps to the rule. The rule list shows how many issues a folder has.
- Organize → Suggest Order shows the folder's rules in a recommended order (cleanup first, then rules that only tag, then moves from the most specific to the broadest) with what changes, and applies it with Undo.
- Organize → Set Up Daily Inbox keeps new files in one inbox folder (for example `Downloads/_Hoje`) for the days you choose and then sorts them. It creates and watches the inbox, moves the sorting rules you pick there with a "Date Added is older than" wait, turns off the ones you pick (such as a rule that makes a folder per day), and adds a rule that sends every other new file to the inbox.
- Testing a rule in the editor now warns when a rule above it takes some of the matched files first, and says which rule and how many files.
- Share a rule’s Basics and Conditions across watched folders. Edits update every linked folder, and each folder has its own actions and enabled setting.
- Review with AI now remembers each review on this Mac: the goal you described, the suggestions you applied or turned down, your replies, and whether you saved the AI's rule, changed it, or undid it. A new review of the same or a similar rule sends the most relevant earlier ones along (up to four), so the AI follows the preferences you stated, doesn't repeat what you turned down, and reuses rules that worked; the review says when it did. Turn it off, forget all remembered reviews, or export them to a file and import it on your other Macs (reviews already there keep their newest version) in Settings → AI → Review Memory. Up to 200 reviews are kept; upload passwords are never stored.
- View as JSON in the rule editor shows the rule's scope, conditions and actions as JSON, ready to read or copy.
- Review with AI (Settings → AI), in the rule editor and in a rule's right-click menu in the rule list, checks a rule with your AI service. You can first describe what the rule should achieve, which gives the AI more context; leave it empty and the AI works the goal out from the rule. Forel explains its conditions and actions to the service, which suggests fixes, safer, faster or simpler ways to do the same, and entirely better approaches, in your Mac's language. You can reply to the AI with new directions or ideas and it updates its suggestions. Choose the ones you want and Apply: the AI writes the rule with them and shows it as JSON, where you can again ask for changes. Use This Rule loads it into the editor, ready to check, test and save, with Undo to go back. It sends the rule, the watched folder's path, the folder's other rules (upload passwords removed), the goal you describe and your replies, never your files' names or contents.
- What a shell script prints now appears in Activity, and a failing script shows its error message instead of only its exit status.
- Shell scripts can run with Zsh or your own login shell (Options → Shell), which reads your profile so tools you set up in your PATH are found. Homebrew's folders are always on the PATH, so tools like exiftool or ffmpeg work without full paths. Shell scripts imported from Hazel keep the shell they used there.
- Shell scripts get more variables besides `$FOREL_FILE`: `$FOREL_NAME`, `$FOREL_STEM`, `$FOREL_EXTENSION`, `$FOREL_DIR`, `$FOREL_FOLDER`, `$FOREL_RULE`, and `$FOREL_CAPTURE_<NAME>` for each named regex group.
- New "Time of day" and "Day of the week" conditions schedule a rule, e.g. only on weekdays after 08:00. Rules are re-checked as soon as such a window opens and at midnight, so files that arrived outside it are handled then.
- Activity → Explain a File… shows, for any file in a watched folder, why each rule did or didn't act on it: which conditions failed, whether the rule is off or doesn't look that deep, or whether it already handled the unchanged file.
- Rules can be shared as links: right-click a rule → Copy Share Link. Opening the link asks before importing the rule into the selected folder, turned off, and lists any actions that run code, delete files, or send files elsewhere.
- New "Mac runs on" condition keeps a rule for when the Mac is on the power adapter (or off battery, or out of Low Power Mode); waiting files are handled as soon as you plug in.
- When a disk with a watched folder is connected (an SD card, an external drive), Forel watches the folder again and runs its rules on what's there. Files it already handled and that haven't changed are left alone.
- New "Rule last ran" condition throttles a rule: "is older than 10 minutes" makes it act at most once every 10 minutes, across all files. Relative durations now also accept minutes and hours.
- Generate Code (Settings → AI, off by default) writes a shell script, AppleScript or JavaScript from a plain-language description using DeepSeek, Alibaba Model Studio, or another OpenAI-compatible service with your own API key. It runs only when you press the button, sends your description and the names of the command-line tools installed on your Mac (never file names or contents), and shows the script for review before it replaces yours. The API key is stored in your Keychain.
- Settings → AI can list the models your service offers: click the button next to the Model field and pick one instead of typing its ID. Typing still works for services that don't list their models.
- Settings → Permissions shows whether Forel has Full Disk Access and links straight to it. With it on, macOS stops asking separately for Desktop, Documents, Downloads and each external or network drive.
- Rules can be shown as a table with an inspector beside it (toggle next to the filter): select several rows to enable, disable, duplicate or delete them together, double-click to edit. The detailed list stays available.
- Find Rule (⌘K or the magnifying glass) searches every rule in every watched folder by name, condition or action, opens the one you pick, or starts a new rule named after what you typed in the folder you choose.
- The rule filter now also finds rules by their conditions and actions and their settings (e.g. "pdf" or "Documents"), and shows what matched under the rule's name.
- Activity has a new Event Log next to Action History: every file the watcher saw this session and what the rules made of it, including files no rule matched, Run Now and Dry Run results, and disks that weren't connected. It can be filtered by text and by kind and is kept in memory only.
- Action History can be filtered by rule, file, action or message.
- `./build.sh signing-setup` creates a free local signing certificate once; builds and DMGs you make yourself are then signed with it, so macOS keeps Forel's folder and Full Disk Access grants across restarts, rebuilds and reinstalls instead of asking again.
- Rules that depend on time ("is older than", "is within the last", "Date last matched") are now re-checked on a schedule (every 30 minutes by default, adjustable in Settings → Automation) and when the Mac wakes, so a file that turns 30 days old is handled without anything else touching it. A rule never repeats on a file it already handled unless the file changed.
- New "Date last matched" and "Times matched" conditions remember, per rule, when and how often it matched each file, even after a rename — "Times matched is 0" runs a rule only the first time.
- New "Duplicate" condition matches a file whose exact contents already exist in the same folder (or its subfolders); the oldest copy never counts as a duplicate, so it's the one that stays.
- Regex conditions can capture values with named groups, like `(?<year>\d{4})`, and every action that takes tokens can reuse them as `{year}` — in a rename pattern, a destination folder, or a Finder comment. The rule editor lists the tokens a condition captures.
- New Convert actions: Convert Image (JPEG, PNG, HEIC or TIFF, optionally scaled down to a maximum size), Compress PDF, and Make PDF Searchable, which adds selectable text to scanned PDFs and turns scanned images into searchable PDFs with on-device OCR. Originals that get replaced go to the Trash and come back with Undo.
- Settings → Automation can empty old items out of the Trash: delete items after a number of days, keep the Trash under a size, or both. Turning a limit on shows exactly what would be deleted first, and deleted items are listed in Activity.
- New "Document (AI)" condition asks Apple Intelligence, on this Mac, whether a file fits a description such as "a bank slip (boleto)", and rename patterns accept `{ai:QUESTION}` to name files with a value it reads from the document. Requires macOS 26 with Apple Intelligence turned on; otherwise the condition explains why it can't match.
- `forel://` links let Shortcuts, Raycast, Alfred and scripts run a folder or a single rule, re-check rules, pause or resume watching, and open Forel — e.g. `forel://run?folder=/Users/you/Downloads`. Settings → Automation lists them.
- Running `./build.sh` from a terminal without a command, or `package` without a version, now walks you through the command, architecture, version (suggesting the next patch, minor, or major release), and signing, then shows the equivalent one-line command; scripts and CI are unaffected. `./build.sh --help` lists every option.
- The rule list gained a filter field, Collapse All, and a Select mode for enabling, disabling, or deleting several rules at once.
- Rule context menus now offer Duplicate, Move to another folder, and Copy to another folder; copies start disabled and moves keep each rule's history attached.
- The rule editor's test results can now be filtered to matched files only, hiding the sample list of non-matches when you just want the count.
- Unsigned packages are now properly signed for this Mac (ad-hoc when no certificate is available) instead of carrying only a bare build signature, so macOS can attribute permission grants to Forel.
- The dev build now signs its app bundle with an available code-signing identity, so macOS remembers folder- and volume-access permission grants across rebuilds instead of asking again every time.
- Added a ready-to-import rule pack for property documents (matrícula/RGI with page and cartório capture, IPTU, escritura, locação, condomínio, aluguel, certidão); rules import disabled for a dry run before enabling.
- Text recognition of images and scanned PDFs now prefers Portuguese with English fallback, so accents like "matrícula" survive matching and captures on Brazilian documents.
- Rename captures support a `|padN` (2–9) transform that zero-pads purely numeric captures, so page numbers sort correctly (`fls02` before `fls10`).
- Finder comments now accept the same tokens as rename patterns, so a comment can carry values captured from the document itself.
- The rename editor explains the `{content:…}` transforms and the Finder comment field points out it accepts the same tokens.
- Rename patterns (and folder destinations) can now pull values out of the file's own contents with `{content:REGEX}` — e.g. `{content:IPTU (\d{4})}-iptu({content:INSCRIÇÃO:\s*([\d.]+-\d)})_{content:^([A-ZÀ-Ú ]+)$|title}.{extension}` renames a tax PDF to `2026-iptu(2.038.592-8)_Maria Tereza Alcure Dias Leite.pdf`. A trailing `|title`/`|upper`/`|lower` transforms the captured text, and a token that finds nothing fails the action with a clear message instead of producing a half-empty name.
- Rules can now be tested while being edited: a Test button in the editor dry-runs the current draft against the watched folder, showing matched files, how each condition evaluated, and what each action would do — no save needed.
- When a tested rule matches nothing, the editor now explains why: sample files are listed with each condition's pass/fail result.
- Rules can now be imported and exported as `.forelrules` files named after their watched folder, and Hazel exports can be migrated with unsupported parts clearly flagged for review.
- Rules can now mix "match all" and "match any" in one rule by grouping conditions: each group matches all or any of its conditions, and the rule matches all, any, or none of the groups. Existing rules keep working unchanged.
- Right-clicking a watched folder in the sidebar now offers Show in Finder.
- Activity can now be opened from the bottom of the sidebar, next to Settings.
- When Run Now has failed actions, its result now stays on screen with a Show in Activity link to see what went wrong.
- Automatic rules now notify you once when a disk or network share they move or copy to isn't connected, and run again on the waiting files as soon as it's back.
- Added a getting-started example for lowercasing filenames and replacing spaces with underscores, with guidance on how scripts receive files.
- The menu bar quick panel now shows recent activity across all folders, showing the 10 latest actions first and loading more as you scroll.
- Added a Sync Folders action that mirrors relative file changes between two folders, can run two-way, and can move counterpart files to the Trash when deletions are propagated.
- The menu bar icon can now be hidden while Forel remains available from Finder or Spotlight.
- Rules can now match when none of their conditions pass and can evaluate Finder comments, file paths, folder item counts, last-opened dates, image dimensions, photo capture dates, PDF page counts, and Spotlight metadata.
- Rules can now sort items into subfolders, synchronize copies to another folder, create ZIP archives, edit Finder comments and item attributes, open or reveal items, and create Finder aliases.
- Rules can now upload matched files to FTP, SFTP, and WebDAV destinations.
- Rules can now process a matched folder's contents or ignore an item before it reaches later rules.

### Changed
- The menu bar quick panel no longer shows the Last 30 Days success and failure counters, and its folder, rule, and history counts now appear in a simpler Overview row.
- Rule actions now show their execution order and can be reordered with move controls or drag and drop.
- The menu bar quick panel now counts the rules of all folders instead of only the folder selected in the main window.
- Settings → About now shows the version, build, copyright, and repository link, matching the About Forel window.

### Fixed
- Reopening Forel from Finder, the Dock or the menu bar after closing its window now brings the window back instead of doing nothing.
- Forel now runs only once: launching it again while it's already running brings the running copy's window forward instead of starting a second copy that would run every rule twice.
- File > New Forel Window (⌘N) is gone; Forel now has a single main window.
- Renaming no longer fails when a file with the target name already exists: re-deliveries of the same document — whether byte-identical or re-printed with identical text — converge on the one renamed copy (the duplicate goes to the Trash, undoable), and genuinely different files get the usual " (1)" suffix instead of being left behind with the old name.
- Contents conditions now match regardless of letter case, so a rule searching for "Fernanda Freitas" also finds "FERNANDA FREITAS" in a document. Regex conditions keep their own case rules.
- Forel now re-registers itself to start at login when macOS loses the registration (a system update or cleaner app can remove it), and Settings warns with a fix instead of showing the toggle as on when Forel isn't actually set to launch.
- The menu bar icon now appears when Forel starts at login, without having to reopen the app.
- Run Now no longer reports failed actions as applied: its result now counts applied, failed, skipped, and pending actions separately.
- Dry Run now warns when a Move or Copy destination can't be reached or written to, such as a disconnected disk or network share.
- Folders on a network share chosen through Network in the folder picker no longer stop working later.
- When a Move or Copy fails because a disk or network share isn't connected, Activity and Dry Run now name it.
- Rules with a Size condition no longer crash when the entered size is an extremely large number.
- Rules no longer move or change macOS system files such as a folder's custom icon file, so folders keep their custom icons. iCloud placeholders, volume system folders, and Windows `Thumbs.db` / `desktop.ini` files are ignored too.
- Automatic rules now wait until an arriving file or folder has finished being written before acting on it, so AirDrop transfers, Finder copies, and other in-progress files are no longer moved while incomplete or left behind as empty duplicates. Pausing automatic watching during a transfer also keeps rules from running when it completes. Files still being copied by Finder are also skipped by Dry Run and Run Now.
- Files downloaded with Firefox are no longer moved before the download finishes, which left an empty file at the destination and the real download renamed with " (1)".

## [1.0.9] - 2026-10-02

### Fixed
- About Forel now displays the app name, version, build number, copyright, and repository link.
- Automatic rules now keep processing simultaneous file arrivals when an earlier file takes time to move to another disk or network folder.
- Activity timestamps now follow the Mac's current locale, time zone, and clock format instead of displaying UTC.
- Automatic watching can now be paused or resumed from the main window and Settings, with a clear explanation above paused rules.
- File actions no longer crash when macOS or a network volume returns a file identifier outside the signed integer range.

## [1.0.8] - 2026-07-24

### Fixed
- The Forel logo now appears correctly in the menu-bar quick panel and app header in universal builds.

## [1.0.7] - 2026-07-24

### Changed
- Releases now provide one universal DMG for Apple Silicon and Intel Macs, while automatic updates remain compatible with older architecture-specific downloads.

### Fixed
- Add Tag and Remove Tag actions now require at least one tag before a rule can be saved.
- Rule editor sheets now grow taller with the main window instead of staying fixed at their default height.
- Rule editor validation errors now appear together at the top of the editor instead of inside separate sections.

## [1.0.6] - 2026-07-15

### Added
- Added an Open Application action that launches a chosen app, with an option to pass the matched file to it.
- Watcher notifications: a new toggle in Settings lets you enable or disable system notifications when automatic rules process files.
- Move to Folder, Copy to Folder, and Rename actions now support {year}, {month}, and {day} tokens — e.g. a destination of Backup/{year}-{month} automatically sorts files into monthly folders, creating them as needed.

### Changed
- Settings now opens in its own window, with a "Settings…" item under the Forel menu and the standard ⌘, shortcut, instead of being a pane inside the main window.
- Forel now requires macOS 13 Ventura or later, down from macOS 14 Sonoma.

### Fixed
- Opening Forel's main window from the menu-bar quick panel now reliably switches the top menu bar to Forel's own menu (Forel, File, Edit, View…) instead of sometimes leaving the previous app's menu showing.
- Opening the Permissions tab in Settings no longer hitches while it checks whether Music/TV are running.

## [1.0.5] - 2026-07-06

### Added
- Rule editor now validates conditions and actions before saving — empty condition values, invalid regex, empty destination or rename pattern are reported on save instead of silently causing wrong behaviour.
- About Forel panel now shows the app icon, name and version.

### Changed
- Removed the Light/Dark theme override from Settings; Forel now always follows the system appearance.
- When no rules exist, the action bar is hidden and a centered "New Rule" button is shown in the empty state.
- The "Clean file name" option in Rename actions now transliterates any script (Cyrillic, Arabic, CJK, German ß…) to a universal ASCII slug.

### Fixed
- Move to Trash no longer blocks with a "file already at destination" error when an identically-named file is already in the Trash.

## [1.0.4] - 2026-07-01

### Changed
- Release downloads are now signed with an Apple Developer ID certificate and notarized by Apple so macOS can verify their publisher.

### Fixed
- Fixed exact Name exclusions with file extensions being ignored when combined with other conditions.

## [1.0.3] - 2026-06-22

### Added
- Added grouped watcher notifications that summarize automatically applied rule actions without sending one alert per file, with a Settings toggle to turn them on or off.
- Added an Uncompress action for ZIP archives, with conflict handling and action chaining on the extracted item.
- Added the ability to change the path of an existing watched folder while keeping its rules.

## Fixed
- Fixed the menu bar panel staying open after clicking elsewhere.
- Fixed the automatic watcher potentially missing files when macOS reports dropped filesystem events by rescanning the affected folder while still skipping unchanged files.

## [1.0.2] - 2026-06-22

### Added
- Added an Uncompress action for ZIP archives, with conflict handling and action chaining on the extracted item.
- Added the ability to change the path of an existing watched folder while keeping its rules.
- Added expandable rule cards that show each rule's conditions and actions directly in the rule list.
- Each rule now shows its run count from the last 30 days, hidden when there's nothing to show, and the menu bar quick panel has a "Last 30 Days" section with success and failed totals across all rules.

### Changed
- Dry Run now shows each matched file's full path beneath its name.
- Refreshed the menu bar quick panel with a cleaner header, bordered footer buttons, and a background that now properly adapts to Light mode instead of always looking dark and hard to read.

### Fixed
- Fixed expanded/collapsed rule cards resetting after restarting the app.
- Fixed incomplete browser downloads from Safari, Chrome, Firefox, and other common downloaders being treated as ready documents and moved before the download finished.
- Fixed the automatic watcher potentially missing files when macOS reports dropped filesystem events by rescanning the affected folder while still skipping unchanged files.
- Fixed a crash that could happen when dropping a large batch of files into a watched folder while the app window was also active (e.g. running Run Now, switching folders) — all database access from the app now goes through the same lock the watcher already used.
- Fixed the app icon appearing off-center and larger than other apps' icons in the Dock and Cmd-Tab switcher.

## [1.0.1] - 2026-06-22

### Added
- Added an Import to Library action that can add files to the Music, Photos, or TV native macOS libraries. When a file is already present you can choose to skip it (leave the library untouched) or replace it (remove the existing entry before re-importing). File format compatibility is checked before each import, and importing into Photos requires granting access in System Settings.
- The Contents condition now uses on-device Vision OCR and the Apple Neural Engine to extract text from scanned PDFs and images — everything stays private and works offline, with no data sent to the cloud.
- Added image OCR support for WebP, GIF, BMP, JPEG 2000, and Photoshop files.
- Added content extraction support for Office template formats (.dotx, .xltx, .potx).
- Added a Permissions section to Settings showing the status of Photos and Music/TV automation access, with buttons to grant access or open the relevant System Settings pane.

### Changed
- Activity and Dry Run text (file paths, messages, rule names) can now be selected and copied.
- Import to Library now only offers Skip and Replace as conflict options (Rename removed), with Skip as the default.
- The action kind and condition kind pickers now show SF Symbol icons and are grouped into labelled sections.
- Forel's app identifier moved to `com.lab421.forel`. Existing rules, history, and settings carry over automatically.

### Fixed
- The watcher now also ignores Microsoft Office lock files (`~$...`) and macOS resource-fork files (`._...`), in addition to `.DS_Store`.

## [1.0.0] - 2026-06-21

🎉🍾 **Forel is exiting beta.** This release marks the transition to a stable. Faster, safer, and ready for everyday use.

### Added
- Added an options button to the Rename action with a "Clean file name" toggle that strips accents and special characters, lowercases, and converts camelCase and spaces to hyphens.
- Added a directory filter and paginated loading to Activity so large histories open faster.
- Added an option to Move to Folder and Copy to Folder rules for handling a file that already exists at the destination: rename the new file (default), replace the existing file (sent to the Trash, not deleted), or skip the file to avoid creating a duplicate.
- Added a History retention setting to limit stored activity entries, with automatic background cleanup of entries older than the configured number of days.

### Changed
- Dry Run, Run Now, and the automatic watcher now always agree on what a rule would do to a file, including which files are skipped, blocked, or already sorted — no more surprises between a preview and what actually happens.
- Undo now refuses to act if the file changed since the original action, or if an active rule would immediately reprocess the restored file, instead of silently restoring the wrong file or letting the watcher redo what was just undone.
- Copy to Folder is no longer undoable — a copy is an independent file once created, not something to roll back.
- The action options button in the rule editor is now hidden for actions that have no options instead of showing an empty popover.
- Database upgrades now run through an ordered migration list to keep future updates safer.

### Fixed
- Fixed a rare crash in automatic history cleanup caused by unsynchronized database access from background threads.
- Fixed history retention cleanup incorrectly comparing dates across timezones — dates are now always stored and compared in UTC.
- Fixed the watcher re-evaluating every file once after migrating to the new path-state schema, instead of trusting a matching fingerprint.
- Fixed Run Script actions hanging forever when the script doesn't exit — they now time out after 60 seconds.
- Delete now permanently removes the file instead of moving it to the Trash (undo is no longer available for Delete).
- Fixed rename patterns containing `/` being able to move files outside the source directory — they now produce an error instead.
- Rename patterns are now validated against macOS filename rules (`.`, `..`, trailing spaces/dots, max length) and show live warnings in the editor.
- Fixed Dry Run showing an empty action area instead of explaining when a matched rule has no actions.
- Fixed Activity becoming unresponsive when opening very large history logs.
- Fixed renamed or moved files being immediately reprocessed by the watcher and receiving repeated rename suffixes.
- Fixed Dry Run crashing when a very large folder produced too many preview matches.
- Fixed rules stopping after a successful Move to Folder action instead of continuing with later actions on the moved file.
- Fixed Dry Run showing rename actions as unavailable after a simulated move when the rename pattern only used the file name.
- Fixed unreadable rule editor selectors in Light mode.
- Fixed Dry Run hiding files that matched a rule with conditions but no actions.
- Fixed a bug where a destination conflict could rename a file mid-move into a numbered duplicate that Dry Run never showed.
- Fixed the automatic watcher repeatedly re-running a Copy to Folder rule on the same untouched file, flooding Activity with duplicate entries.
- Fixed the automatic watcher logging a spurious "doesn't exist" entry for a file it had just successfully moved, caused by a duplicate filesystem notification for the same change.

## [0.1.0-beta.5] - 2026-06-19

### Added
- Added a Run Shortcut rule action that lists macOS Shortcuts and lets each action choose matched-file or no-input mode.
- Added a Settings toggle to show or hide Forel's Dock icon while the app keeps running.
- Added drag-and-drop reordering for watched folders in the sidebar.

### Fixed
- Fix hidden title window
- Adding an already-watched folder now shows a clear explanation instead of a database error.

## [0.1.0-beta.4] - 2026-06-18

### Added
- Added metadata conditions for matching files by download website and download app, backed by macOS where-from metadata.
- The Contents condition now matches text inside PDFs (including scanned PDFs via OCR), Word documents, Excel spreadsheets (.xlsx), PowerPoint presentations (.pptx), Apple iWork documents (Pages, Numbers, Keynote), OpenDocument files (.odt, .ods, .odp), RTF files, and images (via OCR), and the Dry Run shows which content was read.
- The Contents condition can also match other indexed formats (.xls, .ppt, Pages, Numbers, Keynote, OpenDocument, EPUB) through the macOS Spotlight index, for "contains" matching when the file has been indexed.

### Changed
- The rule editor now warns that all-level subfolder scans can slow execution in folders with many files.

### Fixed
- Dry Run and Run Now no longer scan nested folders when only current-folder rules are enabled.
- The main window now has a larger minimum size so rule controls stay visible when resized.

## [0.1.0-beta.3] - 2026-06-18

### Added
- Dry Run now shows detailed per-file rule previews, including matched
  conditions, planned actions, source/target paths, and statuses such as
  "would run", "would skip", and "blocked by conflict".
- Dry Run now detects destination conflicts for move, copy, rename, trash,
  and delete previews without modifying files.
- Action history now records skipped and failed actions, including the reason
  or error message when available.
- Run Now shows a loading state while it's working and a confirmation
  message with the result once it's done.

### Changed
- New installs now start at login by default, and start with watching
  paused until you've set up your folders and rules.
- The old Preview action is now presented as Dry Run in the UI.
- The Dry Run window is larger to make rule details easier to inspect.
- The menu bar panel has more top padding so its header is not cramped under
  the popover arrow.
- The History view now groups activity by batch and file, shows full
  original path -> result path flow, and displays explicit status badges.
- Size conditions now default to MB instead of bytes.
- Crisper, better-sized menu bar icon.

### Fixed
- Fixed the "Update available" banner text getting cut off in the menu bar
  panel.
- Dry Run now follows simulated rename paths when evaluating following rules,
  matching the real execution order more closely.
- Condition rows in the rule editor now align consistently to the left.

## [0.1.0-beta.2] - 2026-06-17

### Fixed
- Fixed rules getting stuck when chained after a rename.
- Fixed the update checker sometimes offering an older alpha release
- Hardened folder-watching against a rare internal timing issue (no
  user-visible change).
- Rules with an invalid regex condition now show an error right in the
  editor and can't be saved, instead of silently never matching any file.
- Fixed the update checker occasionally announcing an update that wasn't
  actually downloadable yet, right after a new version was tagged.

## [0.1.0-beta.1] - 2026-06-17

The app has been rewritten from scratch in Swift, replacing the previous
Tauri + React + Rust stack (archived under `tauri/`). This isn't a port for
its own sake: a native SwiftUI/AppKit app gives Forel direct, low-level
control over the things that matter most for a file-automation tool —
FSEvents watching, the menu bar, window/login-item behavior, native macOS
look and feel — without a JS runtime or webview in the loop. It's a better
foundation for where the project is going: a simple, fast, and efficient
macOS-native experience, aimed at being a credible alternative to Hazel.

### Added
- Full native rewrite: SwiftUI/AppKit app shell (`ForelApp`) over a Swift
  core package (`ForelCore`) with its own rule engine, SQLite persistence,
  and FSEvents-based folder watcher.
- Menu bar quick panel: watching toggle, per-folder enable switches, and an
  activity summary, without opening the main window.
- Settings: appearance (theme, accent color), start at login, and update
  preferences, backed by the same SQLite `app_settings` table as the rest
  of the app's state.
- Self-updater: checks GitHub Releases for newer tags (every 12h, plus a
  manual "Check Now"), shows a prominent in-app banner and a menu bar badge
  when an update is available, and installs it in place — no Sparkle
  dependency, no appcast required.
- Action history with undo/redo per entry and per batch.

### Changed
- Continues the existing `0.1.0.x` line started by the Tauri-era alphas
  below — this beta is the same product, rebuilt on a native stack, not a
  fresh project.

### Removed
- The Tauri/React frontend and Rust backend are no longer the active app;
  the source is kept under `tauri/` for reference only.
- Sparkle dependency (was already disabled in dev builds; replaced by the
  GitHub Releases-based updater above).

## [0.1.0-alpha.8] - 2026-06-17
- Drag & drop to reorder rules.
- Homebrew distribution pipeline.
- Tray icon rebuilds on theme change, with a status dot.

## [0.1.0-alpha.7] - 2026-06-16
- Fixed a bad release ID in the publish workflow.

## [0.1.0-alpha.6] - 2026-06-16
- Date-based rule conditions.
- Launch at login preference.
- Integration tests; public module boundaries for testability.

## [0.1.0-alpha.5] - 2026-06-16
- Versioning fix in the release pipeline.

## [0.1.0-alpha.4] - 2026-06-15
- Prevented undoing activity newer than the undo target.
- Refactored rule application to run on folder update/toggle.
- Auto-focus the new rule title field; pause watcher during update checks.

## [0.1.0-alpha.3] - 2026-06-15
- Update checks run on app launch and every 4 hours.
- Persisted app settings, including paused/watching state.

## [0.1.0-alpha.2] - 2026-06-15
- Fixed the release tag; settings panel now shows the running version
  dynamically instead of a hardcoded string.

## [0.1.0-alpha.1] - 2026-06-15
- Action history with undo support.
- Rule recursion depth limits and scoped evaluation.
- Auto-update support and a release workflow.

## [0.1.0-alpha] - 2026-06-15
- First tagged release: rule engine (name, extension, kind, size, color
  label, custom tags), preview before running rules, tray icon with status
  indicator, CI and release workflows.
