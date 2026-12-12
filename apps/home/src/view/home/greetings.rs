//! What Home says when its Home button is tapped again: a greeting and a wish, both in one
//! language picked at random ("Xin chào · Chúc bạn đọc sách thật vui."), the greeting the
//! notification's title. Latin scripts only: the UI fonts have no CJK.

/// (greeting, wishes) per language.
const LANGUAGES: &[(&str, &[&str])] = &[
    ("Hello", &[
        "Happy reading!",
        "May today's pages treat you well.",
        "Have a calm and lovely day.",
        "One more chapter? Go on.",
        "Wishing you a good book and a warm drink.",
    ]),
    ("Xin chào", &[
        "Chúc bạn đọc sách thật vui!",
        "Chúc bạn một ngày bình yên.",
        "Thêm một chương nữa nhé?",
        "Chúc bạn một ngày tràn đầy năng lượng.",
        "Mong những trang sách hôm nay thật hay.",
    ]),
    ("Bonjour", &[
        "Bonne lecture !",
        "Belle journée à vous.",
        "Encore un chapitre ?",
    ]),
    ("Hola", &[
        "¡Feliz lectura!",
        "Que tengas un buen día.",
        "¿Un capítulo más?",
    ]),
    ("Hallo", &[
        "Viel Spaß beim Lesen!",
        "Einen schönen Tag noch.",
        "Noch ein Kapitel?",
    ]),
    ("Ciao", &[
        "Buona lettura!",
        "Buona giornata!",
    ]),
    ("Olá", &[
        "Boa leitura!",
        "Tenha um ótimo dia.",
    ]),
];

/// The message for the random number `r`: "Greeting · wish" (the card's title, its text).
pub fn pick(r: u64) -> String {
    let (greeting, wishes) = LANGUAGES[(r % LANGUAGES.len() as u64) as usize];
    let wish = wishes[((r >> 32) % wishes.len() as u64) as usize];
    format!("{} · {}", greeting, wish)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn every_language_has_wishes_and_a_short_greeting() {
        for (greeting, wishes) in LANGUAGES {
            assert!(!wishes.is_empty());
            // The card takes "Title · rest" apart only for a short title.
            assert!(greeting.chars().count() <= 24);
        }
    }

    #[test]
    fn picks_a_greeting_and_a_wish_of_one_language() {
        for r in [0u64, 1, 7, u64::MAX, 0x1234_5678_9abc_def0] {
            let text = pick(r);
            let (greeting, wish) = text.split_once(" · ").unwrap();
            let (_, wishes) = LANGUAGES.iter().find(|(g, _)| *g == greeting).unwrap();
            assert!(wishes.contains(&wish));
        }
    }
}
