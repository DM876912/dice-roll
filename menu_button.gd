extends "res://reactive_button.gd"
## The main menu's buttons.
##
## The treatment itself lives in reactive_button.gd, which the shop's
## buttons use too -- twenty price buttons and one giant PLAY button
## should feel like the same game. This file is the menu's name for that
## button, and it pins the menu's settings so a change to the shared
## defaults does not silently change the menu.
##
## The base class already carries the menu's values (a full-strength
## gold glow, a 1.06 pop, a shine sweep and a click), so there is
## nothing to override here yet.


func _ready() -> void:
	# The menu's buttons are the biggest interactive things on the
	# screen, so they get the boldest treatment of any button in the
	# game.
	super._ready()
	glow_strength = 0.85
	glow_colour = Color(1.0, 0.82, 0.36)
	pop_scale = 1.06
	shine_enabled = true
	click_sound = true
