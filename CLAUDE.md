# codename

## Design rules

### No ripples, ever

Clicking a button (or any clickable row, tile, chip or menu item) never
plays Material's ripple or splash animation. Hover and press shades
only. This is set once in `buildAppTheme()` (`splashFactory:
NoSplash.splashFactory` on the theme and on the shared button style),
so every button gets it without being asked. Never set another
`splashFactory` (`InkRipple`, `InkSparkle`), and don't add per-widget
workarounds: rely on the theme.

### Rounded corners: one radius everywhere

Every rounded corner in the app uses the same radius: **4px**, defined once as
`formRadius` / `formShape` in `lib/app_theme.dart`. This applies to every
feature, existing and new:

- buttons, toggles (e.g. the Board/List switcher), the floating + button
- inputs, dropdowns and their menus, chips, tags and labels
- empty-state boxes
- tiles and swatches (images, colors), sidebar rows, menu buttons

Rules:

- Use `formRadius` / `formShape` (or rely on the theme from `buildAppTheme()`).
  Never hard-code another radius such as `BorderRadius.circular(8)`.
- No pill (stadium) shapes for anything.
- To change the corner radius, change `formRadius` only, so everything stays
  in step.
- Icon-only buttons (+, ✕, ⋯, arrows) use it too: their hover and press
  highlight is a 4px rounded square, never a circle (set app-wide via
  `iconButtonTheme`).
- Exceptions: things that are truly circular by design (avatars) stay
  circles. The done checkbox is a 4px rounded square like everything
  else. A project's color mark is a 4px rounded square
  (`ProjectIcon` in `lib/projects/project_logo.dart`), with its logo on
  it when it has one.
- One exception: a whole board column being dragged (its drag feedback
  and the drop highlight) uses a slightly rounder **6px**
  (`containerRadius` / `containerShape`), because 4px looks too sharp at
  that size. Columns have no background panel: cards sit straight on the
  background. Dialogs and everything else stay at 4px.
- Task cards (and the empty slot a dragged card leaves) are square: no
  radius.
- The list view's table is square (no radius): the header box, each
  group's box and the row hover highlight. The chips inside rows (due
  date, tags, projects) keep 4px.
- The Activity page is square too, styled like the list view: each
  day's rows boxed together on the card shade, with no radius anywhere
  on it (rows, the day count, the time box, the dismiss button).

- The project dashboard (`lib/projects/project_dashboard.dart`, the
  header toggle's third view) is square too: its tiles sit on the card
  shade with no radius, packed edge to edge in each section (no gaps,
  one shared border line between neighbours), right under the heading. Its section headings look
  exactly like board column headings (frosted, 14/w600
  title, count chip, 26px button). The description is read only there;
  it's written in the project dialog. Its numbers come from
  `projectStats` (`project_stats.dart`, unit tested), never worked out
  in widgets.

### List and column headings: one style

Every heading over a list or column looks exactly the same: the board's
columns, the list view's sections, Activity's days, the dashboard's
sections, the Company page's lists, and any new one, without being
asked. Use `ListHeading` (`lib/widgets/list_heading.dart`), or for a
heading that needs more (the board's editable column name),
`listHeadingTitleStyle`, `listHeadingPadding`, `HeadingCount` and 26px
buttons, as `ColumnHeader` does.

- On frosted glass (`FrostedHeader`), title 14/w600, its count in a
  chip beside it, buttons (26 square) at the right; the row is 26 tall
  with 10 above and below, so every heading is the same height with or
  without buttons.
- No margin under it: the content sits right on the heading. Space goes
  above a heading (between groups), never between it and its content.
- One line between heading and content, never two: when the content
  starts with its own border (a boxed list, rows with a top line), the
  heading has no line (`line: false`).
- The count chip is square on the square pages (Activity, Company, the
  list view; `squareCount`), 4px elsewhere.

### Dropdown menus: the sort menu's style

Every new dropdown or pop-up menu (a picker, a ⋯ menu, a select's
list) looks and behaves like the board's sort menu (`BoardSortButton`),
without being asked: it fades in and out at full size, outlined, with
no shadow, its right edge at the button's, and it closes half a second
after the pointer leaves it. Open it with `showFadeMenu` (or
`LeftMenuButton` with `fade: true`), both in
`lib/widgets/left_menu_button.dart`, passing `closeAfterLeaving:
const Duration(milliseconds: 500)`; never Material's `MenuAnchor`,
`DropdownButton` menu or a bare `showMenu`. Items are `PopupMenuItem`s
36 tall, text 13, with a check (`Symbols.check`, 16) at the right of
the one in effect, kept enabled so they don't dim (see the list
table's Column picker, `_ColumnLabel` in `task_card.dart`).

### Form fields: one height

Every boxed one-line field is the same height, **36px**
(`formFieldHeight` in `lib/tasks/form_buttons.dart`): text inputs,
select boxes, and selects showing a pick (the Column picker, the
Assignee search, the due date and time, Reminder). Set it with
`InputDecoration(constraints: formFieldConstraints)`, never with
padding alone: padding, fonts and the Mac's compact density all change
a field's natural height. Dropdown items stay on one line (`maxLines:
1`, ellipsis) so a long choice can't make the box taller.

### Colors: everything follows the background color

Surfaces, borders and hover shades are never hard-coded. They come from
`context.colors` (`AppColors` in `lib/app_theme.dart`), which is worked out
from the background color picked in Settings. A background image is only
drawn over that color; it never changes the colors: darker sections mix in black, borders and hover
fills mix in white. Use `context.colors.surface`, `.column`, `.card`,
`.cardBorder`, `.formBorder`, `.fieldBorder`, `.hover`, `.divider`, etc.
Highlights (buttons, the selected project) use the accent from Settings:
`Theme.of(context).colorScheme.primary`.

Text colors follow it too, since the background can be light (even white):
never hard-code `Colors.white` or a gray for text, icons or outlines. Use
`context.colors.text`, `.mutedText` and `.placeholder`. On an accent fill
use `colorScheme.onPrimary`, which is the near-black `accentText`
(#141414) whatever the accent, white only on an extremely dark one
(`onAccentColor`), and on any other fill (a swatch) use
`contrastOn(fill)`.

Labels and icons are `.text` (white): section headings, the Settings
button, table headers, due date and project chips. `.mutedText` is only
for inactive or secondary things: completed tasks, counts, descriptions,
empty-state hints.

### Text selection: black on white

Selected text in every text field is black on a white highlight,
whatever the theme (`selectionFill` / `selectedTextColor` in
`lib/widgets/selected_text.dart`). Flutter can't recolor selected text
from the theme, so the controller does it: use `AppTextController`, never
a plain `TextEditingController`. A controller with its own
`buildTextSpan` (e.g. `RichTextController`) passes its spans through
`withSelectedText`.

### Icons

Use Material Symbols (`Symbols.*` from `material_symbols_icons`), never
`Icons.*`: the theme sets a lighter stroke weight (300) that only the
Symbols font supports. The one exception is `Icons.circle`, solid dots
such as the unread marker (Symbols' circle is an outline).

### Every view fades in

Every view's content fades in when it opens, without being asked: a
project's board, list and dashboard (`TasksPage`), Activity, Company, and
any new view. Wrap the content under the view's header (`FrostedBar`) in
`FadeInView` (`lib/widgets/fade_in_view.dart`): 250ms, eased out,
starting after the frame that builds it, never faster than a 60fps step
per frame (so a slow first frame doesn't eat the fade). The header
itself doesn't fade. Key it (or the view) to fade in again when what it
shows changes.

### Modals from a view center in its pane

Every modal opened from inside a view pane (a project's board, list or
dashboard, Activity, Company, and any new view) is centered in that
pane, right of the sidebar, never in the whole window, without being
asked. Open it with `showPaneDialog` (`lib/widgets/pane_dialog.dart`),
never a bare `showDialog`; the backdrop still dims the whole window.
Examples: the status updates dialog, Delete column, search, and the
project dialog when the dashboard opens it. A dialog the sidebar opens
(Settings, New project, the sidebar's Edit project) stays centered in
the window (`inPane: false`). The task editor is a panel at the right,
not a centered modal.

### Every page's bottom fades out

Every view or page that scrolls down to the bottom of the window fades
out at the bottom (`BottomFade`, in `lib/widgets/bottom_fade.dart`),
like the board columns, the list view, Activity and the dashboard. This
applies to every new view, without being asked. For a plain scrolling
page, use `BottomFadeScrollView`, which also keeps the scrollbar out of
the fade (see below). Leave room at the end (`bottomFadeHeight`, or
`fabClearance` where the New task button is) so the last content can
scroll clear of the fade.

### Fades never cover scrollbars

Wherever a scrolling list fades out (a `ShaderMask`, e.g. `BottomFade`),
the scrollbar must not fade with it. A scrollable's automatic scrollbar
is drawn inside it, so it ends up under the mask. Always:

- turn the automatic one off around the scrollable:
  `ScrollConfiguration.of(context).copyWith(scrollbars: false)`, and
- put an explicit `Scrollbar(controller: …)` **outside** the
  `ShaderMask`, sharing the list's `ScrollController`.

Examples: the board columns (`task_board.dart`), the list view
(`tasks_page.dart`), Settings, the search results and the dashboard
(through `BottomFadeScrollView`).

### Scrollbars sit in the gutter

A page's inner scrolling area (a board column, the list view, the
Focus list, the Company page's panel and lists, and any new one) puts
its scrollbar in the gutter beside its content, never over it, without
being asked. The 8px bar is centred in the gap or margin to the right
of the content; the content keeps its width and place.

- Draggable bars: the scroll view reaches into the gutter and its
  content stops short by as much (right padding inside the scroll view
  equal to the reach; see the Company and Focus pages). Reach 14 for a
  16px gap, 18 for a 24px margin (the bar is 2px in from its box's
  edge).
- A scroll view already spanning the margin (the list view): move the
  bar in with `ScrollbarTheme(crossAxisMargin: …)` (8 for a 24px
  margin). Material's `Scrollbar` has no `padding`.
- A bar that's never dragged (`interactive: false`, the board's
  columns) may simply be painted past its column (`OverflowBox`, see
  `_PanelScroll` in `task_board.dart`): the overflow can't be hit.

### Scrollbars never jitter

A lazy list (`ListView`, `SliverList`) only lays out the items near the
screen and guesses the height of the rest. When items differ in height,
the guess (and so the scrollbar thumb) changes as it scrolls: the thumb
jitters. This has come up twice. So:

- Lists of items that vary in height (board columns: cards with images,
  labels, subtasks) give every item its real height but build only the
  ones near the view: `_CardList` in `task_board.dart` (a
  `Column` in a `CustomScrollView`; off-screen cards are empty boxes
  of their last measured height, kept across projects; cards never
  measured are built a few per frame after the board opens). Never build every item: anything that
  rebuilds them all (a theme change, every frame of its animation) then
  costs as much as the whole list, and big projects lag.
- Don't use a `SingleChildScrollView` for anything that scrolls on
  the Mac: whenever it's laid out again (a hover changing under the
  pointer is enough) it snaps back from the stretch past the end, so
  the scrollbar jumps. Use a `CustomScrollView` (`shrinkWrap: true`)
  with a `SliverToBoxAdapter`, as the board columns and
  `BottomFadeScrollView` do.
- Long lists that must stay lazy (the list view) make every item
  nearly the same height: one row per item, not one item per group.
- Check with the real data: measure `maxScrollExtent` while scrolling;
  it shouldn't change.

## Performance: smooth at any size

Every change must stay smooth with thousands of tasks, without being
asked. Check this as part of the work, not after a complaint. The
Stress Test project (thousands of tasks) is the yardstick for anything
touching boards, lists, the sidebar, dialogs or animations.

- **Never read the store in `build`.** No `repo.current()`,
  `inProject()`, `viewsIn()`, `activity.current()` and the like in a
  build method, **including as an argument** (`StreamBuilder`'s
  `initialData`, a widget's parameter): Dart evaluates it on every
  rebuild even when it's thrown away, and each call decodes every
  record. Read once in the State (`late final`) or compute when the
  data actually changes.
- **Make streams once.** `repo.watch()` in `build` gives a new stream
  each time, so a `StreamBuilder` unsubscribes, subscribes again and
  starts over (and can set off more rebuilds). Keep them in `late
  final` fields, or one per key (per profile, per project).
  For stored data, use `Watched` (`lib/widgets/watched.dart`):
  `Watched(watch: repo.watch, current: repo.current, builder: ...)`
  calls both once; give it a key when what it watches changes.
- **Opening or closing something on top doesn't rebuild what's
  under it.** A dialog, panel, menu or form opening or closing may
  rebuild itself and the one thing it highlights, not the page, the
  board or the sidebar. Use a `ValueNotifier` and a small listener for
  "which task is open" style state, never `setState` on the page.
- **No big re-layout during an animation.** While a route slides in
  or out, nothing else may animate size or position across a large
  subtree (a whole form, a board): freeze such animations while the
  route isn't current (see `RichTextEditor`), and start scrolls or
  other follow-ups after the transition (see `_CardList._onOpenTask`).
- **Long lists build only what's near the screen** (see "Scrollbars
  never jitter" above); never build every item. Off-screen items are
  one spacer per run (heights added up), not a widget each, and work
  done in the background (measuring cards) waits until the board has
  faded in and is capped per frame for the whole board.
- **A list that rebuilds itself reuses what it built.** A column that
  rebuilds itself every frame (measuring, scrolling a band) hands back
  the same card widgets for unchanged tasks (`_CardList._slotFor`), so
  only new cards build; rebuilding every visible card each frame made
  big boards' first seconds 35-45ms a frame. Background work (measuring)
  also pauses while a task's form is open or sliding, and picks up once
  it's closed.
- **Decoding is shared.** `LocalStore.all` returns the same
  unmodifiable map until the collection changes, and repositories
  decode it once per change (`TaskRepository._visible`,
  `ActivityRepository._all`, keyed on `identical`). Don't mutate what
  they return; copy it.
- **Measure, don't guess.** When something might be slow, time the
  frames: in a widget test with the stress DB (time each `pump`, count
  rebuilds with `debugOnRebuildDirtyWidget`), and for the real thing,
  the running app's timeline through its VM service
  (`Animator::BeginFrame` for the UI thread, `Rasterizer::DoDraw` for
  drawing) plus `getCpuSamples` for what's slow. Aim for every frame
  under 16ms in this debug build, apart from the one frame that
  builds something new (a form opening), which must stay well under
  50ms. Report the numbers before and after. Startup and first-run
  numbers come from a profile build (`flutter run --profile
  --endless-trace-buffer`): a debug build compiles code as it first
  runs, so its first seconds are several times slower than the real
  app.
- **Clean up after driving the app.** Clicks simulated in the running
  app through the VM service add mouse devices; they stay (hovering
  whatever passes under them) until removed with a
  `PointerRemovedEvent`. Hot restart the app when done.

## Profiles

Each person using the app has a profile (`lib/profiles/`, collection
`profiles`, synced): first and last name, a photo, their own theme, and a
personal project. Which profile is using this Mac is kept locally
(`ui/session`).

- Theme settings (accent, background) belong to the current profile:
  `SettingsRepository` reads and writes `Profile.theme`, so switching
  profiles switches the theme. Don't store per-person settings anywhere
  else.
- A personal project is a `Project` with `ownerId` set to its profile. Use
  `visibleProjects(projects, profileId)` wherever projects are listed: it
  hides other profiles' personal projects. Personal projects can't be
  edited at all (no rename, color, logo or delete): the sidebar shows
  no edit button for them.
- The avatar (`ProfileAvatar`) is a circle by design, like the color dots.
- Favorite (starred) projects belong to the profile too:
  `Profile.favoriteProjects`, in the order starred, set with
  `ProfileRepository.setFavorite`. The sidebar lists them under
  Favorites (via `favoriteProjects()`, which skips deleted and personal
  ones), and they stay under Projects as well.
- Tasks point at a profile with `Task.assigneeId` (null = unassigned; an
  id with no matching profile also shows as unassigned). Widgets look
  profiles up through `ProfilesScope.maybeOf(context)`, which sits above
  the navigator so dialogs see it; `AssigneeAvatar` draws the avatar.

## Comments

Tasks have comments (`lib/comments/`, collection `comments`, synced),
kept apart from the task record so people commenting at once don't
overwrite each other. They're posted straight away, not with the task
form's Save.

- A comment's body is Markdown with paragraphs, **bold** and links only:
  the editor offers just those (`RichTextEditor(tools: commentTools)`),
  and `CommentRepository.add` strips anything else (`commentMarkdown`).
- Each comment tells the task's assignee (unless they wrote it): an
  `ActivityKind.commented` activity with a short `excerpt`.
- The task form finds the store through `CommentsScope` (above the
  navigator, like `ProfilesScope`); without one it has no comments.
- Rich text shown read only (comments, a project's description) uses
  `RichTextView`: drawn like the editor, links open on click.

## Reminders

A task can remind its assignee before it's due (`Task.reminder`,
minutes before; null for none; only with a due date). They're **local**
macOS notifications (`flutter_local_notifications`), scheduled with the
system so they go off even when the app is closed: no server, no push.

- Which reminders to schedule, when and what they say is worked out by
  `plannedReminders` (`lib/reminders/reminders.dart`, unit tested): only
  the current profile's assigned tasks, not checked off, still to come,
  soonest first, at most 60 (macOS keeps 64). A task due any time that
  day counts as due at 9 AM.
- `ReminderService` keeps macOS's schedule in step with it whenever
  tasks, projects or the profile change. Clicking a notification opens
  the task on its origin board.
- Permission is asked the first time a reminder is picked in the task
  form (`RemindersScope`), not at launch.

## Sync database (Supabase)

The Postgres tables the app syncs with are created by the migrations in
`supabase/migrations/` (Supabase CLI format: `<timestamp>_<name>.sql`).
They mirror `appSchema` (`lib/sync/app_schema.dart`), and
`test/supabase_migrations_test.dart` fails when the two drift.

- When a model gains a synced field (anything added to `appSchema`), add
  a **new** migration file with `alter table ... add column if not
  exists`; never edit one that has been applied.
- Columns are named exactly as the app's fields (camelCase, quoted).
  Lists and objects are `jsonb`, dates and times `timestamptz`, and
  `dueDate`/`dueTime` stay `text`. Everything but `id` is nullable.
- Every table has `id text primary key`, `updated_at timestamptz` (written
  by the app: no trigger may overwrite it, or last-write-wins breaks) and
  `deleted_at timestamptz` (soft deletes, so deletes sync).
- Row Level Security is on with no policies, so Supabase's public API
  can't touch the tables; the app connects directly as `postgres`.
- Apply with `supabase link --project-ref <ref>` then `supabase db push`,
  or paste the file into the dashboard's SQL editor. In the app, use the
  direct connection or the **session** pooler (port 5432) with SSL on,
  not the transaction pooler (6543).

## Orgs (in progress)

Businesses are kept apart by orgs, enforced in the database
(`supabase/migrations/*_orgs.sql`), never only by the app.

- Everyone signs in (Supabase Auth, email + 6-digit code). Each account
  has one **personal space** (an org of kind `personal`, just them, plan
  `free`) and at most one **business org** (kind `business`), as
  `owner`, `admin` or `member` (`org_members`).
- Every synced record has an `"orgId"`. Row Level Security gives each
  person only their orgs' records; inside an org, other people's
  personal projects (and their tasks and comments) and other people's
  Activity stay hidden.
- Orgs, memberships, invites and claimed email domains change only
  through the `public.*` functions (`ensure_personal_space`,
  `create_business_org`, `join_org`, `invite_member`, `change_role`,
  `remove_member`, ...), which check the caller's role; clients can't
  write those tables.
- Where a licensed org's data lives (`org_connections`) is the
  owner's alone; each member's own database login
  (`member_credentials`) is readable by that member and the owner.
- Files in the hosted bucket (`codename`) live under `<orgId>/...`;
  members reach their own orgs' folders only.
- Signing in (`lib/account/`): `AccountService` (unit tested with a fake
  `AuthBackend`) and the `SignInPage`, the app's only screen while
  signed out. Offline-first: the account and session are kept in the
  local `ui` collection, so the app opens straight away without a
  connection; only the service refusing the session signs the Mac out.
  The Mac's data belongs to the first account that signs in on it
  (`ui/macOwner`); another account is refused until data is kept per
  account. The hosted service's URL and publishable key are in
  `HostedService` (never a secret key).
- The rules are tested against a **test** Supabase project by
  `test/supabase/orgs_rls_test.dart` (skipped without
  `SUPABASE_TEST_*` settings, kept in the git-ignored `.env.test`).
  Change a rule, run it.

## Files online (Supabase Storage)

Records only hold file names; the files themselves (task images and
attachments, profile photos, background images) go to a private
Supabase Storage bucket (`files`, made by the `*_file_storage.sql`
migration), connected in Settings › Data › Files (`lib/files/`).

- `FileSync` sends this Mac's files up, fetches other Macs', and deletes
  online what's deleted here. Paths are `tasks/<file>`,
  `profiles/<file>`, `backgrounds/<file>`. Files never change once
  written (a new image is a new name), so each is sent and fetched once;
  what's been sent is kept in the local `file_sync` collection (not
  synced).
- A new kind of file a record refers to must be added to the `files:`
  list in `main.dart`, and its repository must report deletions
  (`onFileDeleted`).
- Show a local file through `ArrivingFile` (`lib/files/arriving_file.dart`),
  never a bare `Image.file`/`FileImage`: it rebuilds the image when the
  file arrives from storage (an image widget doesn't retry by itself).
- The app uses the project's secret key (kept on the Mac, like the
  database password); the bucket has no policies, so nothing else can
  read it.

## MCP server

The app can run an MCP server for AI assistants (`lib/mcp/`), switched on
in Settings › MCP. It listens on 127.0.0.1 only (default port 7429, path
`/mcp`, Streamable HTTP, JSON responses, no SSE) and needs the bearer
token shown in Settings. The switch, port and token are kept on this Mac
(`ui/mcp`, not synced).

- Tools (`McpTools`) go through the same repositories as the screens, so
  changes appear live, record activity and sync. Never write the store
  directly from a tool.
- Tools act as the current profile and only see `visibleProjects`.
- A tool's mistake (unknown task, bad date) throws `McpToolError`: it's
  returned to the assistant as `isError`, not a protocol error.
- When a task or project gains a field worth reading or setting, add it
  to the tools' JSON and schemas.
- `get_task` lists a task's comments; `add_comment` adds one as the
  current profile.
- Files (card images, attachments) come in as base64 `data`, a `url`
  or a `path` (`lib/mcp/mcp_files.dart`), checked by their first bytes,
  not their names. The app is sandboxed, so a path usually can't be read:
  agents should send data or a url.

## Before shipping: compliance reminder

When the user talks about shipping, releasing, distributing or
publishing the app (App Store, notarizing, a public download, a hosted
sync service), stop and remind them of this checklist first, and offer
to make any changes it needs. None of it is done yet.

- **Privacy law (GDPR, UK GDPR, CCPA and the like):** applies if the
  app collects personal data that leaves the device (profiles' names
  and photos, analytics, crash reports). Needs a privacy policy and a
  lawful basis; collect as little as possible.
- **Apple distribution:** outside the App Store, a Developer ID
  signature and notarization; on it, privacy "nutrition labels", a
  privacy policy link and App Review. The bundle ID is still
  `com.example.codename`: change it before shipping.
- **Encryption export:** App Store Connect asks. Standard HTTPS/TLS is
  usually exempt, but it still has to be declared.
- **Open-source licences:** check the Flutter packages' and bundled
  fonts' licences, and ship their notices.
- **Accessibility:** not usually required by law for a small app, but
  government and enterprise buyers may ask for a VPAT/WCAG statement.
- **Deleted data is kept forever:** deleting a record only sets
  `deleted_at`; the server keeps the whole row (title, description,
  comments, file names) and each Mac keeps a tombstone, and nothing ever
  purges them. That conflicts with privacy law (deleted should mean
  gone) and grows every table. Plan, one nightly `pg_cron` job:
  - Strip a deleted row to `id`, `orgId`, `updated_at`, `deleted_at` at
    once (Undo still works: the Mac re-saves from its own copy), unless
    a "Recently deleted" view is wanted, which keeps content until the
    purge.
  - Hard-delete tombstones older than a window (suggested 30 days).
    Not straight away: an offline Mac learns of deletes from them, and
    without one it would upload the task again.
  - Record how far back the server has purged; a Mac whose last sync is
    older does a full check instead of an incremental sync, dropping
    what the server no longer has rather than re-uploading it (the
    delicate part: unit test it in the sync engine). Each Mac also
    purges its own synced tombstones past the window.
- **Sign-in security:** signing in is email + a 6-digit code, so an
  account is only as safe as its email inbox, and codes can be phished
  (a fake site relays them). Before release: remove the temporary
  `123456` bypass (anyone can sign in as anyone with it), keep codes
  single-use and short-lived (5–10 minutes), and check Supabase Auth's
  rate limits on attempts per email and IP. Then consider **passkeys**
  (Touch ID on the Mac): they can't be phished or reused. Keep email
  codes for signing up and recovering an account, and offer a passkey
  for everyday sign-in (check Supabase Auth's passkey/WebAuthn support
  first).
- **Orphaned files are never cleaned up:** files in storage that no
  record refers to (the Developer view lists them) stay, and are paid
  for. Plan: a scheduled Edge Function (`pg_cron` + `pg_net`, after the
  tombstone purge) that deletes them through the Storage API (not SQL on
  `storage.objects`), only once they're older than a grace period
  (about 7 days: a Mac can upload a file before its record syncs), and
  counting soft-deleted records as references until they're purged.
  Take the referenced file names from one SQL function shared with the
  Developer view, so the two can't drift.

- **Updates (outside the App Store):** the App Store updates apps by
  itself; a direct download needs its own updater. Plan, both parts:
  - **Sparkle** (`auto_updater` package, which wraps Sparkle 2 on the
    Mac): the app checks an appcast (an XML feed listing releases)
    that we host (GitHub Releases, S3 or Supabase Storage), shows the
    standard "new version available" window with release notes, and
    installs and relaunches, or updates in the background if the
    person allows it. Needs Developer ID signing and notarization on
    every build, an EdDSA key pair (the private key signs each update
    and never goes in the repo; the public key goes in the app), and
    Sparkle's XPC services plus their entitlements, since the app is
    sandboxed. Sparkle compares the build number (the `+N` in
    `pubspec.yaml`'s version), so it must go up with every release.
  - **Minimum app version:** a `min_app_version` the server holds
    (e.g. a row the app reads at launch and on sync). A Mac below it
    stops syncing and tells the person to update, so a release that
    changes the database (a new migration) can't be undone by an old
    copy writing stale or missing fields. Raise it only for releases
    that break older copies; patch and minor releases stay optional
    through Sparkle. Keep the version comparison in a unit-tested
    function, and decide whether a blocked Mac keeps working offline
    (it should: only sync stops).

SOC 2 isn't required: it becomes relevant only with a hosted service
that stores customers' data, or enterprise customers who ask for it.
This is not legal advice; suggest a lawyer before a public launch.
