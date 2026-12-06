import UIKit

/// The genre badges that ship with the app (one small glass badge per genre, in the bundle's
/// GenreBadges folder) and the matching from an artist's genre tags to one of them.
///
/// Badge artwork: independent interpretations built on Material Design Icons (Apache 2.0); see
/// the README and licence files in the GenreBadges folder.
enum GenreBadgeCatalog {
    /// Every badge by its file name (without ".png").
    static let slugs: Set<String> = [
        "ambient", "dark-ambient", "space-ambient", "tribal-ambient", "ambient-americana", "blues",
        "acoustic-blues", "boogie-woogie", "country-blues", "electric-blues", "delta-blues", "chicago-blues",
        "classical-music", "western-classical-music", "east-asian-classical-music", "south-asian-classical-music", "maqamic-music", "baroque-music",
        "chamber-music", "orchestral-music", "opera", "modern-classical", "romanticism", "choral",
        "country", "alt-country", "americana", "bluegrass", "country-pop", "traditional-country",
        "honky-tonk", "country-folk", "contemporary-country", "western", "dance", "alternative-dance",
        "disco", "electronic-dance-music", "dance-pop", "house", "techno", "trance",
        "drum-and-bass", "dubstep", "breakbeat", "electro", "uk-garage", "grime",
        "hardcore-edm", "hard-dance", "future-bass", "eurodance", "nu-disco", "jungle",
        "amapiano", "breakcore", "easy-listening", "lounge", "exotica", "space-age-pop",
        "light-music", "electronic", "idm", "glitch", "synthpop", "synthwave",
        "vapor", "vaporwave", "electropop", "hyperpop", "indietronica", "bit-music",
        "chiptune", "dungeon-synth", "chillout", "downtempo", "trip-hop", "progressive-electronic",
        "electroacoustic", "folktronica", "witch-house", "drift-phonk", "experimental", "drone",
        "free-improvisation", "sound-collage", "musique-concrete", "plunderphonics", "sound-art", "tape-music",
        "folk", "contemporary-folk", "traditional-folk-music", "indie-folk", "folk-pop", "neofolk",
        "avant-folk", "hip-hop", "boom-bap", "trap", "drill", "cloud-rap",
        "experimental-hip-hop", "conscious-hip-hop", "abstract-hip-hop", "hardcore-hip-hop", "gangsta-rap", "g-funk",
        "dirty-south", "crunk", "jazz-rap", "pop-rap", "emo-rap", "instrumental-hip-hop",
        "lo-fi-hip-hop", "latin-rap", "turntablism", "memphis-rap", "phonk", "rage",
        "industrial-noise", "industrial", "noise", "post-industrial", "harsh-noise", "power-electronics",
        "ebm", "jazz", "bebop", "hard-bop", "big-band", "cool-jazz",
        "swing", "jazz-fusion", "jazz-funk", "latin-jazz", "avant-garde-jazz", "free-jazz",
        "modal-jazz", "smooth-jazz", "spiritual-jazz", "vocal-jazz", "post-bop", "soul-jazz",
        "metal", "heavy-metal", "black-metal", "death-metal", "doom-metal", "thrash-metal",
        "progressive-metal", "power-metal", "alternative-metal", "nu-metal", "metalcore", "deathcore",
        "sludge-metal", "stoner-metal", "post-metal", "symphonic-metal", "folk-metal", "gothic-metal",
        "industrial-metal", "grindcore", "groove-metal", "djent", "musical-theatre-and-entertainment", "cabaret",
        "show-tunes", "rock-musical", "operetta", "new-age", "celtic-new-age", "neoclassical-new-age",
        "tibetan-new-age", "pop", "alt-pop", "art-pop", "indie-pop", "baroque-pop",
        "city-pop", "j-pop", "k-pop", "c-pop", "latin-pop", "europop",
        "bubblegum", "teen-pop", "traditional-pop", "adult-contemporary", "pop-rock", "afrobeats",
        "french-pop", "girl-group", "boy-band", "sophisti-pop", "sunshine-pop", "psychedelia",
        "psychedelic-rock", "psychedelic-pop", "psychedelic-folk", "psychedelic-soul", "neo-psychedelia", "stoner-rock",
        "tropicalia", "punk-post-punk-hardcore", "punk-rock", "post-punk", "hardcore-punk-family", "hardcore-punk",
        "post-hardcore", "emo", "midwest-emo", "screamo", "pop-punk", "ska-punk",
        "folk-punk", "art-punk", "gothic-rock", "dance-punk", "coldwave", "proto-punk",
        "randb-soul-funk", "rhythm-and-blues", "contemporary-randb", "alternative-randb", "soul", "neo-soul",
        "funk", "p-funk", "new-jack-swing", "hip-hop-soul", "trap-soul", "acid-jazz",
        "deep-soul", "reggae-ska-dancehall", "reggae", "dub", "roots-reggae", "ska",
        "dancehall", "rocksteady", "regional-music", "african-music", "afrobeat", "arabic-music",
        "asian-music", "caribbean-music", "european-music", "south-american-music", "brazilian-music", "hispanic-music",
        "gospel", "calypso", "soca", "salsa", "reggaeton", "cumbia",
        "bachata", "samba", "bossa-nova", "mpb", "tango", "flamenco",
        "qawwali", "rock", "alternative-rock", "indie-rock", "shoegaze", "dream-pop",
        "grunge", "britpop", "post-grunge", "hard-rock", "progressive-rock", "art-rock",
        "post-rock", "math-rock", "noise-rock", "garage-rock", "glam-rock", "blues-rock",
        "folk-rock", "country-rock", "surf-music", "rock-and-roll", "new-wave", "industrial-rock",
        "experimental-rock", "jazz-rock", "rap-rock", "southern-rock", "singer-songwriter", "chanson-a-texte",
        "nueva-cancion", "spoken-word", "poetry", "stand-up-comedy", "radio-drama", "interview",
        "speeches", "soundtrack", "film-score", "video-game-music", "ambient-pop", "darkwave",
        "krautrock", "field-recording", "asmr",
    ]

    /// Common tag words that name a genre the pack files under another name.
    private static let aliases: [String: String] = [
        "rap": "hip-hop",
        "randb": "rhythm-and-blues",
        "edm": "electronic-dance-music",
        "indie": "indie-rock",
        "alternative": "alternative-rock",
        "score": "film-score",
        "classical": "classical-music",
        "latin": "hispanic-music",
        "punk": "punk-rock",
        "electronica": "electronic",
        "hardcore": "hardcore-punk",
        "songwriter": "singer-songwriter",
        "soundtracks": "soundtrack",
        "orchestral": "orchestral-music",
        "afropop": "afrobeats",
        "worship": "gospel",
        "christian": "gospel"
    ]

    /// Slugs sorted longest first, so "garage-rock" is tried before "rock".
    private static let longestFirst: [String] = slugs.sorted { $0.count > $1.count }

    private static var images: [String: UIImage] = [:]

    /// The badge for the first tag that names a genre in the pack, or nil when none does.
    static func slug(forTags tags: [String]) -> String? {
        for tag in tags {
            if let match = slug(forTag: tag) { return match }
        }
        return nil
    }

    /// "Nu Metal" -> "nu-metal"; "garage rock revival" -> "garage-rock"; "melodic rap" -> "hip-hop".
    static func slug(forTag tag: String) -> String? {
        let text = normalise(tag)
        guard !text.isEmpty else { return nil }
        if slugs.contains(text) { return text }
        if let alias = aliases[text] { return alias }
        // The longest genre named inside the tag, on whole words.
        let padded = "-" + text + "-"
        if let inside = longestFirst.first(where: { padded.contains("-" + $0 + "-") }) { return inside }
        // A single word of the tag that is a known alias.
        for word in text.split(separator: "-") {
            if let alias = aliases[String(word)] { return alias }
        }
        return nil
    }

    /// Lowercase, "r&b" as "randb", and everything that isn't a letter or digit as one dash.
    private static func normalise(_ tag: String) -> String {
        var text = tag.lowercased()
        text = text.replacingOccurrences(of: "r&b", with: "randb").replacingOccurrences(of: "rnb", with: "randb")
        text = text.replacingOccurrences(of: "hip hop", with: "hip-hop").replacingOccurrences(of: "&", with: " and ")
        var out = ""
        var lastWasDash = true
        for scalar in text.unicodeScalars {
            if CharacterSet.alphanumerics.contains(scalar), scalar.isASCII {
                out.unicodeScalars.append(scalar)
                lastWasDash = false
            } else if !lastWasDash {
                out.append("-")
                lastWasDash = true
            }
        }
        if out.hasSuffix("-") { out.removeLast() }
        return out
    }

    /// The badge image, loaded once per genre. Main thread only (cards draw there).
    static func image(for slug: String) -> UIImage? {
        if let cached = images[slug] { return cached }
        let url = Bundle.main.url(forResource: slug, withExtension: "png", subdirectory: "GenreBadges")
            ?? Bundle.main.url(forResource: slug, withExtension: "png")
        guard let url, let image = UIImage(contentsOfFile: url.path) else { return nil }
        images[slug] = image
        return image
    }
}
