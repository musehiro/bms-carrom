class_name HowToScreen
extends Control

## How to Play: small square window with a red X (like Shadow Assassin).
## P1-3 (2026-11-24): the labelled-board tutorial lives HERE now — the
## home board is the clean hero, and new players learn the parts
## (Pocket, White coin, Black coin, Queen, Centre circle, Diagonal,
## Base line, Striker) from the diagram at the top of this screen,
## drawn by BoardView with show_labels = true on the same sparse
## diagram pieces home used to carry.

signal closed

const RULES_TEXT := """HOW TO PLAY CARROM

SETUP
9 white coins, 9 black coins and the red queen start in the middle. The breaker plays WHITE (with a bought puck set, the light-colour side — the match screen names your actual colour). One board per match. A break that touches nothing does not count: the same player tries again, up to 3 attempts, then the break passes to the opponent.

AIM & SHOOT
• Drag the striker sideways to slide it along your baseline — or drag the baseline itself, or the track under the board.
• Hold the striker a moment, then pull it any way to aim — sideways, back, off a cushion. The line shows where it will go.
• A pull straight across the baseline aims at once, no hold needed.
• Pull further for more power. Release to shoot.
• Pocket one of your own coins (or the queen, legally) and you shoot again. Pocket nothing, or only an opponent's coin, and the turn passes.

THE QUEEN
• Pocket her only after you have pocketed one of your own coins, and never while you owe a due — else she goes back to the centre and you lose your turn. Queen + your FIRST coin together: she still needs covering next shot. Queen + two of your coins together: covered at once.
• Cover her: pocket one of your own coins on the same shot or the very next shot, or she goes back to the centre.
• NEVER pocket your last coin while the queen is still on the board — you LOSE the board. Same if the striker goes in with your last coin while she is still up.

FOULS
• Pocket your own disc/striker = FOUL, always: one of your pocketed coins comes back to the board (placed inside the outer circle) and the turn passes to your opponent — no extra chance, for everyone including bots. If you have pocketed none yet, that coin is owed and paid from your next coin.
• Disc + your own coin together: that coin comes back and the turn passes — you do NOT shoot again. Disc + opponent's coin: their coin stays pocketed, one of yours comes back, turn passes.
• Disc + queen: queen back to centre, one of your coins comes back, turn passes. Queen pocketed too early or while a due is owed: she returns and you lose your turn.
• Pocketing an opponent's coin is not a foul — it stays pocketed (and helps them!).
• Pocketing your opponent's LAST coin loses you the board. Pocketing your last coin AND their last coin together: you win only if you covered the queen.

WINNING & BOARD SCORE
• First to pocket all 9 of your own coins wins the board (queen covered, or already covered by your opponent).
• Official board score: 1 point for each opponent coin left on the board, +3 for the queen only if the board winner covered her (max 12). This is separate from the app coin points shown in the match.
• You have 25 seconds per shot. Two time-outs in a row online = forfeit.

XP & LEVELS
• Online and World Tour matches earn XP. Bot and Freestyle practice matches earn 0 XP — your level grows in matched matches.
• Every coin match pairs exactly the same stake on both sides — never different amounts. We search 10 seconds for a real player with your exact stake first. High-stake matches (◉ 1,000 or more) are big-player matches: both sides are level 20 or higher with a paid disc equipped. Smaller stakes match within ±2 levels. SAME LEVEL always matches your own level.

TIP: Use the aim guide (Full / Basic / Off in Settings). Aim-Assist gives an exact line + pocket glow for an hour — 2,000 coins or 2 short ads."""

static func show_on(parent: Control) -> HowToScreen:
	var h := HowToScreen.new()
	parent.add_child(h)
	return h

func _ready() -> void:
	UiKit.full_rect(self)
	var pop: Dictionary = UiKit.popup_window("HOW TO PLAY", Vector2(620, 780))
	add_child(pop["dim"])
	var box: VBoxContainer = pop["box"]
	var scroll := ScrollContainer.new()
	# Width follows the popup box (Dec 17: a fixed 560 minimum
	# could outgrow a clamped panel); height keeps the diagram.
	scroll.custom_minimum_size = Vector2(0, 640)
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(scroll)
	RoyalUi.make_drag_scrollable(scroll) # v12.8 touch-drag scroll
	# The scroll body holds the labelled-board diagram first, then the
	# rules — the popup itself is fixed-size, so the diagram scrolls
	# with the text instead of pushing the window taller.
	var scroll_body := VBoxContainer.new()
	scroll_body.add_theme_constant_override("separation", 8)
	scroll_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(scroll_body)
	# ---- Labelled board diagram (P1-3, moved from home) ----
	# Same board, same label positions as the old home diagram
	# (BoardView._draw_labels): the labels sit on the empty board
	# areas and never cover a labelled piece. Board-local coords are
	# 680 wide (board spans x 20..700, y 250..930), so the mini is
	# offset (-20, -250) and scaled, exactly as home did it.
	var board_px := 520.0
	var board_center := CenterContainer.new()
	board_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	scroll_body.add_child(board_center)
	var holder := Control.new()
	holder.custom_minimum_size = Vector2(board_px, board_px)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	board_center.add_child(holder)
	var s := board_px / 680.0
	var mini := BoardView.new()
	mini.board_id = Save.equipped_board
	mini.striker_id = Save.equipped_striker
	mini.draw_backdrop = false
	mini.diagram_mode = true # Dec 16: real board under the labels, never white
	mini.show_labels = true
	mini.pieces = _diagram_pieces()
	mini.position = Vector2(-20, -250) * s
	mini.scale = Vector2(s, s)
	holder.add_child(mini)
	var cap := UiKit.muted_label("The board — every part labelled.", 17)
	scroll_body.add_child(cap)
	var text := UiKit.body_label(RULES_TEXT, 20)
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll_body.add_child(text)
	pop["close"].pressed.connect(func() -> void:
		closed.emit()
		queue_free())

## The diagram pieces (moved from home.gd, P1-3): a sparse set so
## every label points cleanly — queen at the centre, one white coin,
## one black coin, striker on the bottom baseline (NOT the standard
## cluster, which would hide the labels).
func _diagram_pieces() -> Array:
	var pieces: Array = []
	pieces.append(CarromPhysics.make_piece("queen", CarromPhysics.BOARD_CENTER))
	pieces.append(CarromPhysics.make_piece("white", Vector2(240, 450)))
	pieces.append(CarromPhysics.make_piece("black", Vector2(480, 720)))
	pieces.append(CarromPhysics.make_piece("striker", Vector2(CarromPhysics.BOARD_CENTER.x, CarromPhysics.baseline_y(0))))
	return pieces
