## Main menu: play, shop, achievements, daily reward, settings and welcome-back
## offline earnings.
##
## Dependencies: Profile, SceneManager, UI, Platform, Audio autoloads
extends Control

const SETTINGS_POPUP: PackedScene = preload("res://Scenes/UI/Popups/SettingsPopup/SettingsPopup.tscn")
const ACHIEVEMENTS_POPUP: PackedScene = preload("res://Scenes/UI/Popups/AchievementsPopup/AchievementsPopup.tscn")
const REWARD_POPUP: PackedScene = preload("res://Scenes/UI/Popups/RewardPopup/RewardPopup.tscn")
const SHOP_SCRIPT: GDScript = preload("res://Scenes/Menus/Shop/shop.gd")

var _daily_pulse: Tween

@onready var _title_label: Label = %TitleLabel
@onready var _subtitle_label: Label = %SubtitleLabel
@onready var _play_button: Button = %PlayButton
@onready var _shop_button: Button = %ShopButton
@onready var _daily_button: Button = %DailyRewardButton
@onready var _quit_button: Button = %QuitButton


func _ready() -> void:
	var config: GameConfig = GameConfig.get_default()
	_title_label.text = config.game_title
	var total_possible_stars: int = config.levels.size() * 3
	_subtitle_label.text = "★ %d / %d" % [Profile.levels.get_total_stars(), total_possible_stars]
	_quit_button.visible = Platform.can_quit_app()
	_shop_button.visible = SHOP_SCRIPT.has_content()
	# A pulse grows around the button's center, so the containers have to size the buttons first.
	await get_tree().process_frame
	TweenFX.pulse_loop(_play_button, 1.04, 1.4)
	_refresh_daily_button()


func _refresh_daily_button() -> void:
	var can_claim: bool = Profile.daily_rewards.can_claim()
	_daily_button.visible = not GameConfig.get_default().daily_rewards.is_empty()
	_daily_button.disabled = not can_claim
	_daily_button.text = tr("Daily Reward") if can_claim else tr("Come back tomorrow!")
	if can_claim and _daily_pulse == null:
		_daily_pulse = TweenFX.pulse_loop(_daily_button, 1.05, 0.9)
	elif not can_claim and _daily_pulse != null:
		_daily_pulse.kill()
		_daily_pulse = null
		_daily_button.scale = Vector2.ONE


## Single-mode games (e.g. the idle battle) skip the level select.
func _on_play_button_pressed() -> void:
	var config: GameConfig = GameConfig.get_default()
	if config.levels.size() == 1:
		LevelBase.start_level(config.levels[0])
	else:
		SceneManager.change_scene(config.level_select_scene)


func _on_shop_button_pressed() -> void:
	SceneManager.change_scene(GameConfig.get_default().shop_scene)


func _on_achievements_button_pressed() -> void:
	UI.open_popup(ACHIEVEMENTS_POPUP)


func _on_settings_button_pressed() -> void:
	UI.open_popup(SETTINGS_POPUP)


func _on_daily_reward_button_pressed() -> void:
	var reward_index: int = Profile.daily_rewards.get_next_reward_index()
	if reward_index < 0:
		return
	var bundle: RewardBundle = GameConfig.get_default().daily_rewards[reward_index]
	var popup: BasePopup = UI.open_popup(REWARD_POPUP, {
		"title": tr("Daily Reward"),
		"subtitle": tr("Day %d") % (reward_index + 1),
		"rewards": bundle.rewards,
		"allow_double": true,
	})
	var multiplier: int = await popup.closed
	var granted: Dictionary[StringName, int] = Profile.daily_rewards.claim()
	for extra_claim: int in multiplier - 1:
		Profile.grant_rewards(granted)
	_refresh_daily_button()


func _on_quit_button_pressed() -> void:
	if await UI.confirm(tr("Quit the game?"), "", tr("Quit"), tr("Cancel")):
		get_tree().quit()
