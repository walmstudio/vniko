module gamescript

// Unofficial port attribution, separate from the original developer credits.
pub const port_credit_author = 'WebMast'

struct PortCreditWords {
	to_v string
	port_first string
	port_second string = 'World Machine Edition'
	platform_first string
	platform_second string = 'Xbox 360 / Linux'
}

fn port_credit_words(lang string) PortCreditWords {
	return match lang {
		'fr' {
			PortCreditWords{to_v: 'Portage du code du jeu vers V', port_first: 'Portage de OneShot :', platform_first: 'sur PSP / PS2 / PS3 /'}
		}
		'es' {
			PortCreditWords{to_v: 'Conversión del código del juego a V', port_first: 'Port de OneShot:', platform_first: 'para PSP / PS2 / PS3 /'}
		}
		'pt_br' {
			PortCreditWords{to_v: 'Código do jogo portado para V', port_first: 'Port de OneShot:', platform_first: 'para PSP / PS2 / PS3 /'}
		}
		'ja' {
			PortCreditWords{
				to_v: 'ゲームコードを V に移植'
				port_first: 'OneShot: World Machine Edition'
				port_second: 'の移植'
				platform_first: 'PSP / PS2 / PS3 /'
				platform_second: 'Xbox 360 / Linux 向け'
			}
		}
		'ko' {
			PortCreditWords{
				to_v: '게임 코드를 V로 이식'
				port_first: 'OneShot: World Machine Edition'
				port_second: '이식'
				platform_first: 'PSP / PS2 / PS3 /'
				platform_second: 'Xbox 360 / Linux용'
			}
		}
		'ru' {
			PortCreditWords{to_v: 'Перевод кода игры на V', port_first: 'Портирование OneShot:', platform_first: 'на PSP / PS2 / PS3 /'}
		}
		'it' {
			PortCreditWords{to_v: 'Conversione del codice di gioco in V', port_first: 'Porting di OneShot:', platform_first: 'per PSP / PS2 / PS3 /'}
		}
		'zh_cn' {
			PortCreditWords{to_v: '将游戏代码移植到 V', port_first: '移植 OneShot:', platform_first: '平台：PSP / PS2 / PS3 /'}
		}
		'zh_cht' {
			PortCreditWords{to_v: '將遊戲程式碼移植至 V', port_first: '移植 OneShot:', platform_first: '平台：PSP / PS2 / PS3 /'}
		}
		else {
			PortCreditWords{to_v: 'Porting the game code to V', port_first: 'Porting OneShot:', platform_first: 'to PSP / PS2 / PS3 /'}
		}
	}
}

pub fn port_credit_lines(lang string) []CreditLine {
	words := port_credit_words(lang)
	return [
		CreditLine{center: words.to_v, header: true},
		CreditLine{center: port_credit_author},
		CreditLine{center: words.port_first, header: true},
		CreditLine{center: words.port_second, header: true},
		CreditLine{center: words.platform_first, header: true},
		CreditLine{center: words.platform_second, header: true},
		CreditLine{center: port_credit_author},
	]
}

// Replace only the original final thank-you card, not other credit cards.
// The source marker is checked before localization.
pub fn (mut b SpecialBox) add_port_credits(original_parts []string, lang string) {
	if b.kind != .credits || original_parts != ['@credits Thanks for Playing!'] {
		return
	}
	b.credits = port_credit_lines(lang)
}

// Hide only the authored thank-you text on the walk-through credits map.
// Keep the original map event, its position and its script intact.
pub fn show_walk_credit(map_id int, original string) bool {
	return map_id != 243 || original != 'Thank you for playing.'
}

const port_walk_credit_baselines = [0, 27, 55, 79, 106, 130, 157]

// Seven visual-only lines fit below the last original attribution (row 146).
// They do not create events, change collision or enter the save format.
pub fn port_walk_credit_position(map_id int, index int, camera Vec2) ?Vec2 {
	if map_id != 243 || index < 0 || index >= port_walk_credit_baselines.len { return none }
	y := (147 * 16 - camera.y) * 2 + port_walk_credit_baselines[index]
	if y < -32 || y > 512 { return none }
	return Vec2{(9 * 16 + 8 - camera.x) * 2, y + 22}
}
