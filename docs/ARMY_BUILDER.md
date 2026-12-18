# Army builder

The application starts at `scenes/army_menu.tscn`. Host and Join currently show
the relay lobby. Build opens the army editor with a short fade.

**Against AI** opens a fresh offline match with the chosen armies and eight
deployments per side. You control Player 1 and the heuristic controls Player 2.
Use **Leave** to return to the menu. Local game is the hot-seat option and uses
its existing saved match.

The menu's `_navigate` opens `ai_game.tscn`, which enables AI on the shared
LocalMatchController. Its frame loop waits for finite board feedback before
submitting the AI's next legal choice through HeadlessMatch's decision API.
GuerraBoard routes human input by the current choice's owner, including
reactions on the other player's turn. Each side acknowledges trigger cues
under its own identity.

Choose 8, 12 or 16 distinct cards including one hero. Click a selected card
to open the board. Gold outlines show legal destinations. Place the hero and
two companions. Click a placed card and its current hex to free the slot, or
choose another outlined hex to move it. Double-click to remove the card.
For example, put the hero in Starting and Mouse Archer in Intermediate.
Add a third unit, name the complete army and save. Older armies need positions.
Saving an existing name replaces that deck. Saved armies can be loaded for editing.
Selecting a saved name immediately fills the centre **Selected army** column
and restores the saved size. The Load deck button reloads the same selection.
Local decks live in Godot's `user://armies.json`, using catalogue UUIDs without
player suffixes and an opening dictionary keyed by those same IDs. Host and
Find validate these armies. In Build, select saved decks for Offline P1 and
P2 / AI before launching. Full catalogue automatically places the first legal
hero and two companions. Custom local snapshots are separate per deck pairing.

Caller map: scene entry `_ready` loads local records and builds the landing menu;
navigation calls `_navigate`, which loads the catalogue and calls `_build_editor`
only on the first Build entry (the landing menu does not load unit textures).
Size and unit controls call `_resize_army` and
`_toggle_unit`, which update `_refresh_selection`. Save calls `_save_deck` and
`_refresh_saved`. The saved picker's `item_selected` signal and Load button call
`_load_deck`. It recognizes earlier numeric sizes and owner-suffixed UUIDs,
then `_refresh_selection` fills the centre list without rewriting the deck.
Row presses and checked catalogue entries call `_queue_map`. After 0.5 seconds,
`_open_pending_card` calls `_show_map`. A double-click removes the card and
cancels the timer through `_close_map` before the preview appears.
Opening Map emits `picked` to `_place`.
`_options` and Match.can_deploy share Opening.permits. Double clicks go to
`_row_input`. Save checks `_complete` and Opening.valid. NetworkSession.make_army
and offline_army prepare cards for Match.start_local_match, which calls
Opening.first before the first Start. HeadlessMatch.start uses Opening.fill.

ArmyMenu._build_editor and _refresh_selection call UnitChoice.populate_row
for both lists. Each portrait uses a 64 × 64 slot with its aspect ratio intact.
The drag preview copies this layout. A long name ends in an ellipsis when the
column narrows, leaving type and life visible. Hover or keyboard-focus a
row to immediately inspect its type, life, deployment regions and the same rule
descriptions used by board hover cards. The right column alternates between
the card inspector and the opening map. The inspector retains the
last inspected card so you can scroll longer rules. Searching or leaving Build
dismisses it. Standard Walk 1 stays searchable and is implicit on cards, without adding units to Match.

The deployment bar is on the left of the card. Starting uses dark red and
Intermediate light red for the user; enemy-side-only deployments use dark/light
blue instead. Front stays grey, matching the roster's region convention. Regions
stack top to bottom in Starting, Intermediate, Front order. These indicate printed
deployment regions, not current board availability. The builder assumes player 1
(red), with player 2 (blue) as the enemy, including rule-text ownership colors.

Search accepts partial names and rule keywords, ignoring case. Each word must
match: `rat fire` finds rats with Fire; `walk`, `bow`, and `reset` also work when
an action is displayed as an icon. `moved` finds Jerboa King. Literal cost
markers work too, so `[S]` matches `[S]` but excludes cards with only `[AS]`.
Clear the field to show the full catalogue.
Filtering never removes selected units or changes the saved deck.

Additional callers: `_build_editor` prepares `_searchable_rules` once per card
and connects search `text_changed` to `_filter_units`. `_ready` creates the shared
inspector through `_build_info_panel`; root `resized` calls `_layout_info_panel`.
Row `mouse_entered` and `focus_entered` call `_inspect_unit`, which installs
`army_unit_choice.gd::make_info_card` content and resets scrolling immediately.
The card decorates rules with `RuleGuide.decorate`; metadata hover signals call
`_show_rule_guide` / `_hide_rule_guide`, using shared `RuleGuide.description`
entries. `_fade_rule_guide` blends an explanation below the rules on ordinary
hover, without Ctrl. Hover Disable or Ember to read its meaning, or hover the
Fire icon for its attack explanation.
`_navigate` and `_filter_units` dismiss the inspector. For example, inspecting
Dormouse Rogue shows a blue Intermediate stripe without a side label.
Ordinary Starting units show a red stripe.

Cursor presentation: both `army_menu.gd::_ready` and `game.gd::_ready` call
`game_cursors.gd::install`, so direct scene launches share the same pixel hand.
Text fields use a parchment I-beam. Godot's native drag/drop shapes use a closed
hand while dragging, a hand/check for accepted drops and a red blocked symbol for
rejected drops. The game's Ctrl-movable inspection panel shows an open hand
before dragging and a closed hand during movement; `_input` and
`_sync_hover_target_input` restore ordinary cursors on release. Cursor art lives
under `assets/ui/*-cursor.svg`, with explicit hotspots in the shared installer.
For example, hover the army name/search field for the I-beam, or drag selected
text within a text field for the native drag/drop feedback.

Drag a selected card in the centre column to reorder the deck. The gold line
marks the insertion point above or below a row. Hold near the top or bottom
to scroll. Dropping on the pinned hero places the card second. For example,
drag the last companion below the hero and save to keep it second on reload.
DeckRow._get_drag_data starts the preview. _can_drop_data checks the source
and _drop_data emits moved to ArmyMenu._move_card. This moves the row and
its selected key together. Cancelling leaves the order and placements intact.

Local play: after entering a name, choose **Local game** to play offline with
both selected armies under your control. A new local match gives each player
eight deployments. Take each side's actions on its turn;
trigger acknowledgements use the existing successive local-player prompts.
No relay connection is required. Leave any occupied online lobby first.
Caller map: the navigation button calls `_navigate("Local game")`, which calls
`_start_local_game`; that opens `game.tscn` with NetworkSession.online disabled.
`local_match_controller.gd::_ready` uses its existing offline starter-army path.
