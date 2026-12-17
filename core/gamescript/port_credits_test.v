module gamescript

fn test_port_credit_card_replaces_only_the_original_thanks() {
	for lang in ['ru', 'en'] {
		mut b := new_special_box(.credits)
		b.credits = parse_credit_lines('Original gratitude')
		b.add_port_credits(['@credits Thanks for Playing!'], lang)
		expected := [
			if lang == 'ru' { 'Перевод кода игры на V' } else { 'Porting the game code to V' },
			'WebMast',
			if lang == 'ru' { 'Портирование OneShot:' } else { 'Porting OneShot:' },
			'World Machine Edition',
			if lang == 'ru' { 'на PSP / PS2 / PS3 /' } else { 'to PSP / PS2 / PS3 /' },
			'Xbox 360 / Linux',
			'WebMast',
		]
		assert b.credits.map(it.center) == expected
		assert b.credits.filter(it.header).len == 5
		lines := b.credit_draw_lines()
		assert lines.first().y >= 0
		assert lines.last().y + 48 <= 480
	}
}

fn test_other_cards_and_boxes_unchanged() {
	mut b := new_special_box(.credits)
	b.credits = parse_credit_lines('Original developers')
	b.add_port_credits(['@credits Original developers'], 'en')
	assert b.credits.len == 1
	assert b.credits[0].center == 'Original developers'
	mut text := new_special_box(.ending)
	text.add_port_credits(['@credits Thanks for Playing!'], 'en')
	assert text.credits.len == 0
}

fn test_port_walk_credits_use_only_free_rows() {
	for i, _ in port_credit_lines('ru') {
		pos := port_walk_credit_position(243, i, Vec2{0, 147 * 16}) or { panic('missing credit') }
		assert pos.x == 304
		assert pos.y == port_walk_credit_baselines[i] + 22
		assert pos.y < (153 - 147) * 32
	}
	assert port_walk_credit_position(242, 0, Vec2{}) == none
	assert port_walk_credit_position(243, 0, Vec2{}) == none
	assert port_walk_credit_position(243, 7, Vec2{0, 147 * 16}) == none
	assert !show_walk_credit(243, 'Thank you for playing.')
	assert show_walk_credit(242, 'Thank you for playing.')
	assert show_walk_credit(243, 'Original developers')
}

fn test_port_credit_words_preserve_attribution_for_every_language() {
	for lang in ['en', 'fr', 'es', 'pt_br', 'ja', 'ko', 'ru', 'it', 'zh_cn', 'zh_cht'] {
		lines := port_credit_lines(lang)
		assert lines.len == 7
		assert lines[1].center == 'WebMast' && lines[6].center == 'WebMast'
		title := lines[2].center + ' ' + lines[3].center
		assert title.contains('OneShot') && title.contains('World Machine Edition')
		platforms := lines[4].center + ' ' + lines[5].center
		assert platforms.contains('PSP / PS2 / PS3 / Xbox 360 / Linux')
		if lang != 'en' { assert lines[0].center != port_credit_lines('en')[0].center }
	}
	assert port_credit_lines('invalid') == port_credit_lines('en')
}
