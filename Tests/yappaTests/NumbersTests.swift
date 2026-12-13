import Testing
import YappaCore

@Test(arguments: [
    ("We need twenty five chairs, not fifteen.", "We need 25 chairs, not 15."),
    ("It costs two hundred dollars.", "It costs $200."),
    ("That is ticket four four one seven. Refunds went out.", "That is ticket 4417. Refunds went out."),
    ("We add fifteen percent to the bill.", "We add 15% to the bill."),
    ("See you on the twenty first of March.", "See you on the 21st of March."),
    ("Wir brauchen fünfundzwanzig Stühle für das Büro.", "Wir brauchen 25 Stühle für das Büro."),
    ("Necesitamos veinticinco sillas para la oficina.", "Necesitamos 25 sillas para la oficina."),
    ("Il nous faut vingt-cinq chaises pour le bureau.", "Il nous faut 25 chaises pour le bureau."),
])
func spokenNumbersAreWrittenAsDigits(spoken: String, written: String) {
    #expect(Numbers.written(spoken) == written)
}

/// Each of these went wrong with the rules as released.
@Test(arguments: [
    "Wait a second, the first one is wrong.",
    "I will be there at six, give me ten minutes.",
    "We did hit one real issue on Monday.",
    "Connect the dot to the line, please.",
    "Tengo un perro y una casa en el campo.",
    "Il est de type alpin, ainsi qu'à Berlin, en Allemagne.",
    "C'est comme un livre d'histoire.",
])
func ordinaryWordsAreLeftAlone(text: String) {
    #expect(Numbers.written(text) == text)
}

@Test(arguments: [
    // Italian has no rules.
    "Ci servono venticinque sedie per l'ufficio.",
    // Too little to tell the language by.
    "Ja.",
    "",
])
func aSentenceInNoKnownLanguageIsLeftAlone(text: String) {
    #expect(Numbers.written(text) == text)
}

@Test func eachSentenceKeepsItsOwnLanguageAndSpacing() {
    let spoken =
        "We need twenty five chairs.  Wir brauchen auch dreißig neue Tische.\nThanks a lot for your help."
    let written =
        "We need 25 chairs.  Wir brauchen auch 30 neue Tische.\nThanks a lot for your help."
    #expect(Numbers.written(spoken) == written)
}

@Test func numbersAreOnUnlessTurnedOff() throws {
    #expect(Config().numbers)
    #expect(try Config(yaml: "numbers: false").numbers == false)
    #expect(Numbers.notice(enabled: true).contains(Numbers.languages + " only"))
    #expect(Numbers.notice(enabled: false).contains("numbers: false"))
}
