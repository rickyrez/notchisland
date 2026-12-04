import Foundation

struct WordOfDay: Codable, Equatable {
    var date: String
    var word: String
    var phonetic: String?
    var partOfSpeech: String?
    var definition: String?
    var example: String?
    var translation: String?
}

/// Kata Inggris harian. Kata berganti otomatis tiap hari (berdasarkan tanggal).
/// - Jenis kata + arti Indonesia: dari tabel di dalam aplikasi (selalu tersedia, tanpa internet)
/// - Definisi Inggris, lafal, contoh: Free Dictionary API, dengan cadangan Wiktionary
enum WordOfDayService {
    private static let cacheKey = "wordOfDayCache2"
    typealias DefInfo = (phonetic: String?, pos: String?, definition: String?, example: String?)

    static let words: [String] = [
        "serendipity", "ephemeral", "luminous", "resilient", "eloquent", "ubiquitous", "meticulous", "candid",
        "tenacious", "ambiguous", "benevolent", "cacophony", "diligent", "empathy", "fortitude", "gregarious",
        "haphazard", "idyllic", "juxtapose", "kinetic", "lucid", "mellifluous", "nostalgia", "oblivion",
        "pragmatic", "quintessential", "resplendent", "solitude", "tranquil", "unwavering", "vivid", "whimsical",
        "zenith", "aesthetic", "bewilder", "catalyst", "dichotomy", "ethereal", "fervent", "gratitude",
        "harmony", "impeccable", "jubilant", "kaleidoscope", "labyrinth", "magnanimous", "nuance", "optimistic",
        "paradigm", "quaint", "reverie", "serene", "tangible", "utopia", "vigilant", "wanderlust",
        "yearn", "zealous", "alacrity", "brevity", "camaraderie", "deference", "effervescent", "flourish",
        "genuine", "hubris", "ingenuity", "jovial", "lethargy", "meander", "nonchalant", "opulent",
        "perseverance", "quell", "rhetoric", "sagacity", "tenuous", "unravel", "venerate", "wistful",
        "exuberant", "zephyr", "abundant", "benign", "coherent", "dexterity", "elated", "frugal",
        "grandeur", "humble", "intrepid", "jaunty", "keen", "lavish", "modest", "nimble",
        "ominous", "placid", "quizzical", "rustic", "sincere", "trivial", "urbane", "vibrant",
        "wholesome", "adept", "blithe", "cogent", "diaphanous", "eclectic", "facetious", "gallant",
        "hedonist", "incisive", "jocular", "kindle", "languid", "mirth", "novel", "obscure",
        "pensive", "quixotic", "radiant", "sanguine", "tacit", "unique", "vestige", "whimsy",
        "yielding", "zeal", "ardent", "bountiful", "candor", "dapper", "elusive", "fathom",
        "gossamer", "hallowed", "immerse", "jubilee", "knack", "legacy", "mosaic", "nurture",
        "orchid", "pinnacle", "quest", "ripple", "solace", "thrive", "umbra", "voyage",
        "willow", "zest", "anecdote", "bastion", "cadence", "demure", "ebullient", "fleeting",
        "gambit", "halcyon", "illustrious", "jargon", "kismet", "lithe", "mirage", "nebulous",
        "odyssey", "panacea", "quagmire", "raconteur", "sojourn", "trepidation", "unfurl", "verdant",
        "wane", "axiom", "bravado", "cascade", "dormant", "epiphany", "feral", "gleam",
        "harbinger", "iridescent", "jettison", "knell", "mettle", "nadir", "omnipresent", "plethora",
        "quandary", "rapture", "sonorous", "tempest", "unassuming", "vanguard", "allure", "bliss",
        "cherish", "dawn", "embrace", "fable", "glimmer", "horizon", "inspire", "journey",
        "kindred", "lullaby", "marvel", "nirvana", "oasis", "paragon", "quiescent", "refuge",
        "sanctuary", "twilight", "umbrage", "vortex", "wonder", "aplomb", "banter", "chimera",
        "dilemma", "enigma", "fiasco", "gamut", "hiatus", "impetus", "jeopardy", "kernel",
        "lucrative", "mundane", "nefarious", "onus", "paradox", "quarrel", "renown", "stoic",
        "taciturn", "unfathomable", "vindicate", "wield", "aegis", "beguile", "clemency", "dissonance",
        "elegy", "fastidious", "garrulous", "hapless", "inchoate", "jocund", "lugubrious", "maverick",
        "nonpareil", "obdurate", "pellucid", "quiver", "recalcitrant", "sycophant", "truculent", "vicarious",
        "winsome", "abate", "bolster", "conundrum", "deluge", "ephemera", "foment", "gambol",
        "hone", "imbue", "juncture", "kudos", "languish", "mollify", "nascent", "obfuscate",
        "pariah", "quibble", "relinquish", "scrutiny", "tirade", "usurp", "venture", "waive",
        "amble", "brisk", "clamor", "dwindle", "endeavor", "falter", "gather", "hover",
        "ignite", "jumble", "kneel", "linger", "muster", "nestle", "ponder", "quench",
        "reckon", "savor", "tether", "unite", "vanish", "wander", "yield", "zigzag",
        "appease", "bestow", "convene", "deduce", "elicit", "foster", "galvanize", "harness",
        "instill", "lament", "mitigate", "navigate", "overcome", "perceive", "quantify", "rectify",
        "scrutinize", "transcend", "undermine", "validate", "warrant", "accrue", "assimilate", "cultivate",
        "delineate", "elucidate", "fabricate", "gravitate", "hypothesize", "illuminate", "kindness", "liberate",
        "manifest", "negotiate", "orchestrate", "permeate", "reconcile", "substantiate", "tantalize", "unearth",
        "visualize", "alleviate", "benchmark", "crescendo", "discern", "embody", "fortify", "gratify",
        "harvest", "imprint", "kinship", "lantern", "meadow", "nectar",
    ]

    /// kata|jenis|arti Indonesia
    private static let offlineTable = """
        serendipity|n|keberuntungan tak terduga
        ephemeral|adj|sekejap; fana
        luminous|adj|bercahaya
        resilient|adj|tangguh; cepat pulih
        eloquent|adj|fasih; pandai berbicara
        ubiquitous|adj|ada di mana-mana
        meticulous|adj|teliti; cermat
        candid|adj|jujur apa adanya
        tenacious|adj|gigih; ulet
        ambiguous|adj|ambigu; bermakna ganda
        benevolent|adj|baik hati; dermawan
        cacophony|n|kekacauan bunyi
        diligent|adj|rajin; tekun
        empathy|n|empati
        fortitude|n|ketabahan
        gregarious|adj|suka bergaul
        haphazard|adj|serampangan; tak beraturan
        idyllic|adj|indah dan damai
        juxtapose|v|menyandingkan
        kinetic|adj|bergerak; kinetik
        lucid|adj|jernih; mudah dipahami
        mellifluous|adj|merdu; semanis madu
        nostalgia|n|nostalgia; rindu masa lalu
        oblivion|n|kelupaan; ketiadaan
        pragmatic|adj|pragmatis; praktis
        quintessential|adj|inti; paling khas
        resplendent|adj|gemilang
        solitude|n|kesendirian
        tranquil|adj|tenang
        unwavering|adj|teguh; tak goyah
        vivid|adj|hidup; jelas
        whimsical|adj|jenaka dan tak terduga
        zenith|n|puncak
        aesthetic|adj|estetis; berkaitan dengan keindahan
        bewilder|v|membingungkan
        catalyst|n|katalis; pemicu
        dichotomy|n|dikotomi; pembagian dua hal yang bertentangan
        ethereal|adj|halus; seperti dari dunia lain
        fervent|adj|bersemangat; sungguh-sungguh
        gratitude|n|rasa syukur
        harmony|n|harmoni; keselarasan
        impeccable|adj|sempurna; tanpa cela
        jubilant|adj|bersorak gembira
        kaleidoscope|n|kaleidoskop; rangkaian warna-warni
        labyrinth|n|labirin
        magnanimous|adj|berjiwa besar
        nuance|n|nuansa; perbedaan halus
        optimistic|adj|optimis
        paradigm|n|paradigma; pola pikir
        quaint|adj|aneh tapi menawan; bergaya kuno
        reverie|n|lamunan
        serene|adj|tenteram
        tangible|adj|nyata; dapat diraba
        utopia|n|utopia; tempat yang sempurna
        vigilant|adj|waspada
        wanderlust|n|hasrat berkelana
        yearn|v|merindukan; mendambakan
        zealous|adj|bersemangat tinggi
        alacrity|n|kesigapan; antusiasme
        brevity|n|keringkasan
        camaraderie|n|keakraban; kebersamaan
        deference|n|sikap hormat; mengalah
        effervescent|adj|berbuih; ceria
        flourish|v|berkembang pesat
        genuine|adj|asli; tulus
        hubris|n|kesombongan berlebihan
        ingenuity|n|kecerdikan
        jovial|adj|periang
        lethargy|n|kelesuan
        meander|v|berkelok-kelok; berjalan santai
        nonchalant|adj|santai; acuh tak acuh
        opulent|adj|mewah
        perseverance|n|ketekunan
        quell|v|meredam; menumpas
        rhetoric|n|retorika; seni berpidato
        sagacity|n|kearifan; kebijaksanaan
        tenuous|adj|lemah; tipis
        unravel|v|mengurai; terungkap
        venerate|v|menghormati dengan khidmat
        wistful|adj|termenung rindu
        exuberant|adj|meluap-luap riang
        zephyr|n|angin sepoi-sepoi
        abundant|adj|melimpah
        benign|adj|jinak; tidak berbahaya
        coherent|adj|runtut; padu
        dexterity|n|kecekatan
        elated|adj|sangat gembira
        frugal|adj|hemat
        grandeur|n|kemegahan
        humble|adj|rendah hati
        intrepid|adj|pemberani
        jaunty|adj|riang dan percaya diri
        keen|adj|tajam; antusias
        lavish|adj|mewah; berlimpah
        modest|adj|sederhana
        nimble|adj|lincah
        ominous|adj|pertanda buruk
        placid|adj|tenang; damai
        quizzical|adj|heran; penuh tanya
        rustic|adj|pedesaan; bersahaja
        sincere|adj|tulus
        trivial|adj|sepele
        urbane|adj|santun dan berkelas
        vibrant|adj|bersemangat; cerah
        wholesome|adj|sehat; bermanfaat
        adept|adj|mahir
        blithe|adj|riang tanpa beban
        cogent|adj|meyakinkan
        diaphanous|adj|tembus pandang; tipis
        eclectic|adj|eklektik; beragam sumber
        facetious|adj|bercanda (tidak pada tempatnya)
        gallant|adj|gagah berani; sopan
        hedonist|n|penganut kesenangan duniawi
        incisive|adj|tajam; lugas
        jocular|adj|jenaka
        kindle|v|menyalakan; membangkitkan
        languid|adj|lesu; santai
        mirth|n|keriangan; tawa
        novel|adj|baru; belum pernah ada
        obscure|adj|tidak jelas; kurang dikenal
        pensive|adj|termenung
        quixotic|adj|muluk-muluk; idealis tak realistis
        radiant|adj|berseri; memancar
        sanguine|adj|optimis
        tacit|adj|tersirat; tak terucap
        unique|adj|unik; satu-satunya
        vestige|n|sisa; jejak
        whimsy|n|keusilan lucu; imajinasi
        yielding|adj|lentur; mengalah
        zeal|n|semangat membara
        ardent|adj|berapi-api
        bountiful|adj|melimpah; murah hati
        candor|n|keterusterangan
        dapper|adj|necis
        elusive|adj|sulit ditangkap
        fathom|v|memahami sepenuhnya
        gossamer|n|benang halus; sangat tipis
        hallowed|adj|dikeramatkan
        immerse|v|membenamkan; mendalami
        jubilee|n|perayaan besar
        knack|n|bakat; kemahiran khusus
        legacy|n|warisan
        mosaic|n|mozaik
        nurture|v|memelihara; membina
        orchid|n|anggrek
        pinnacle|n|puncak
        quest|n|pencarian; misi
        ripple|n|riak
        solace|n|hiburan; penghiburan
        thrive|v|berkembang pesat
        umbra|n|bayangan inti; bagian paling gelap
        voyage|n|pelayaran; perjalanan jauh
        willow|n|pohon willow (dedalu)
        zest|n|semangat; kesegaran
        anecdote|n|anekdot; kisah singkat
        bastion|n|benteng pertahanan
        cadence|n|irama; alunan
        demure|adj|pemalu dan sopan
        ebullient|adj|penuh semangat
        fleeting|adj|sekilas; singkat
        gambit|n|siasat pembuka
        halcyon|adj|tenteram dan bahagia
        illustrious|adj|termasyhur
        jargon|n|istilah khusus; jargon
        kismet|n|takdir; nasib
        lithe|adj|lentur dan gemulai
        mirage|n|fatamorgana
        nebulous|adj|samar; kabur
        odyssey|n|perjalanan panjang penuh petualangan
        panacea|n|obat mujarab
        quagmire|n|rawa; situasi pelik
        raconteur|n|pencerita ulung
        sojourn|n|singgah sementara
        trepidation|n|rasa gentar
        unfurl|v|membentangkan
        verdant|adj|hijau subur
        wane|v|menyusut; memudar
        axiom|n|aksioma; kebenaran dasar
        bravado|n|keberanian pura-pura
        cascade|n|air terjun kecil; mengalir beruntun
        dormant|adj|tidak aktif; tertidur
        epiphany|n|pencerahan mendadak
        feral|adj|liar
        gleam|n|kilau
        harbinger|n|pertanda; pembawa kabar
        iridescent|adj|berkilau warna-warni
        jettison|v|membuang; melepaskan
        knell|n|bunyi lonceng duka
        mettle|n|ketangguhan; keberanian
        nadir|n|titik terendah
        omnipresent|adj|selalu ada di mana-mana
        plethora|n|kelimpahan
        quandary|n|dilema; keadaan serba salah
        rapture|n|kegembiraan luar biasa
        sonorous|adj|menggema; berat dan merdu
        tempest|n|badai
        unassuming|adj|rendah hati; bersahaja
        vanguard|n|barisan terdepan; pelopor
        allure|n|daya tarik
        bliss|n|kebahagiaan sempurna
        cherish|v|menyayangi; menghargai
        dawn|n|fajar
        embrace|v|memeluk; merangkul
        fable|n|dongeng; fabel
        glimmer|n|kerlip
        horizon|n|cakrawala
        inspire|v|menginspirasi
        journey|n|perjalanan
        kindred|adj|sepaham; sekerabat
        lullaby|n|lagu pengantar tidur
        marvel|n|keajaiban
        nirvana|n|nirwana
        oasis|n|oasis
        paragon|n|teladan sempurna
        quiescent|adj|diam; tidak aktif
        refuge|n|tempat berlindung
        sanctuary|n|tempat suci; suaka
        twilight|n|senja
        umbrage|n|rasa tersinggung
        vortex|n|pusaran
        wonder|n|keajaiban; takjub
        aplomb|n|ketenangan percaya diri
        banter|n|canda ria
        chimera|n|khayalan; makhluk dongeng
        dilemma|n|dilema
        enigma|n|teka-teki
        fiasco|n|kegagalan total
        gamut|n|rentang; seluruh jajaran
        hiatus|n|jeda
        impetus|n|pendorong
        jeopardy|n|bahaya; risiko
        kernel|n|inti; biji
        lucrative|adj|menguntungkan
        mundane|adj|biasa; duniawi
        nefarious|adj|jahat
        onus|n|beban tanggung jawab
        paradox|n|paradoks
        quarrel|n|pertengkaran
        renown|n|kemasyhuran
        stoic|adj|tabah; tak menunjukkan emosi
        taciturn|adj|pendiam
        unfathomable|adj|tak terselami
        vindicate|v|membuktikan tidak bersalah; membenarkan
        wield|v|menggunakan; memegang kendali
        aegis|n|perlindungan; naungan
        beguile|v|memikat; memperdaya
        clemency|n|belas kasihan; keringanan
        dissonance|n|disonansi; ketidakselarasan
        elegy|n|elegi; syair duka
        fastidious|adj|sangat pemilih; teliti
        garrulous|adj|banyak bicara
        hapless|adj|malang
        inchoate|adj|baru mulai; belum terbentuk
        jocund|adj|ceria
        lugubrious|adj|muram; sangat sedih
        maverick|n|orang nyentrik; tak mau ikut arus
        nonpareil|n|tak tertandingi
        obdurate|adj|keras kepala
        pellucid|adj|sangat jernih
        quiver|v|bergetar
        recalcitrant|adj|membangkang; sulit diatur
        sycophant|n|penjilat
        truculent|adj|galak; suka bertengkar
        vicarious|adj|dirasakan lewat orang lain
        winsome|adj|menawan
        abate|v|mereda
        bolster|v|menguatkan; menopang
        conundrum|n|teka-teki sulit
        deluge|n|banjir bandang; curahan
        ephemera|n|hal yang cepat berlalu
        foment|v|menghasut; memicu
        gambol|v|melompat riang
        hone|v|mengasah
        imbue|v|meresapi; menanamkan
        juncture|n|titik pertemuan; saat genting
        kudos|n|pujian
        languish|v|merana; terbengkalai
        mollify|v|menenangkan; meredakan
        nascent|adj|baru lahir; baru tumbuh
        obfuscate|v|mengaburkan
        pariah|n|orang buangan
        quibble|v|berdebat soal hal sepele
        relinquish|v|melepaskan; menyerahkan
        scrutiny|n|pengamatan cermat
        tirade|n|ocehan marah panjang
        usurp|v|merebut secara tidak sah
        venture|n|usaha berisiko; petualangan
        waive|v|melepaskan hak; mengesampingkan
        amble|v|berjalan santai
        brisk|adj|cepat dan bertenaga
        clamor|n|hiruk-pikuk; teriakan tuntutan
        dwindle|v|menyusut
        endeavor|n|upaya
        falter|v|goyah; tersendat
        gather|v|mengumpulkan; berkumpul
        hover|v|melayang; berkeliaran
        ignite|v|menyalakan
        jumble|n|campur aduk
        kneel|v|berlutut
        linger|v|berlama-lama
        muster|v|mengumpulkan (tenaga/keberanian)
        nestle|v|meringkuk nyaman
        ponder|v|merenungkan
        quench|v|memuaskan (dahaga); memadamkan
        reckon|v|memperkirakan; menganggap
        savor|v|menikmati sepenuhnya
        tether|n|tali tambatan
        unite|v|menyatukan
        vanish|v|lenyap
        wander|v|berkelana
        yield|v|menghasilkan; mengalah
        zigzag|n|berliku-liku; zig-zag
        appease|v|menenangkan; meredakan
        bestow|v|menganugerahkan
        convene|v|mengumpulkan; bersidang
        deduce|v|menyimpulkan
        elicit|v|memancing; menggali
        foster|v|memupuk; mengasuh
        galvanize|v|menggugah; menggerakkan
        harness|v|memanfaatkan
        instill|v|menanamkan
        lament|v|meratapi
        mitigate|v|meredakan; mengurangi dampak
        navigate|v|menavigasi; menempuh
        overcome|v|mengatasi
        perceive|v|menyadari; memandang
        quantify|v|mengukur secara jumlah
        rectify|v|memperbaiki
        scrutinize|v|memeriksa dengan teliti
        transcend|v|melampaui
        undermine|v|melemahkan perlahan
        validate|v|mengesahkan; membenarkan
        warrant|v|membenarkan; layak
        accrue|v|bertambah; terkumpul
        assimilate|v|menyerap; berbaur
        cultivate|v|membudidayakan; memupuk
        delineate|v|menguraikan; menggambarkan garis besar
        elucidate|v|menjelaskan
        fabricate|v|membuat; mengarang
        gravitate|v|tertarik; bergerak menuju
        hypothesize|v|berhipotesis
        illuminate|v|menerangi; menjelaskan
        kindness|n|kebaikan hati
        liberate|v|membebaskan
        manifest|v|menampakkan; terwujud
        negotiate|v|bernegosiasi
        orchestrate|v|mengatur; mengorkestrasi
        permeate|v|meresap
        reconcile|v|mendamaikan; menyelaraskan
        substantiate|v|membuktikan; menguatkan
        tantalize|v|menggoda; membuat penasaran
        unearth|v|menggali; menemukan
        visualize|v|membayangkan; memvisualisasikan
        alleviate|v|meringankan
        benchmark|n|tolok ukur
        crescendo|n|puncak; peningkatan bertahap
        discern|v|membedakan; menyadari
        embody|v|mewujudkan; menjelmakan
        fortify|v|memperkuat
        gratify|v|memuaskan
        harvest|n|panen
        imprint|n|jejak; cap
        kinship|n|kekerabatan; kedekatan
        lantern|n|lentera
        meadow|n|padang rumput
        nectar|n|nektar; cairan manis bunga
        """

    private static let offline: [String: (pos: String, id: String)] = {
        var d: [String: (pos: String, id: String)] = [:]
        for line in offlineTable.split(separator: "\n") {
            let p = line.trimmingCharacters(in: .whitespaces)
                .split(separator: "|", maxSplits: 2, omittingEmptySubsequences: false).map(String.init)
            if p.count == 3 { d[p[0]] = (p[1], p[2]) }
        }
        return d
    }()

    private static func posName(_ s: String) -> String {
        switch s {
        case "n": return "noun"
        case "v": return "verb"
        case "adj": return "adjective"
        case "adv": return "adverb"
        default: return s
        }
    }

    static func dateKey(_ d: Date = Date()) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: d)
    }

    static func wordFor(_ date: Date) -> String {
        let cal = Calendar.current
        let ref = cal.date(from: DateComponents(year: 2026, month: 1, day: 1)) ?? date
        let days = cal.dateComponents([.day], from: cal.startOfDay(for: ref), to: cal.startOfDay(for: date)).day ?? 0
        let n = words.count
        return words[((days % n) + n) % n]
    }

    /// Memuat kata hari ini. Selalu mengembalikan hasil (minimal kata + jenis + arti Indonesia dari tabel offline).
    static func load(completion: @escaping (WordOfDay) -> Void) {
        let today = dateKey()
        if let data = UserDefaults.standard.data(forKey: cacheKey),
           let cached = try? JSONDecoder().decode(WordOfDay.self, from: data),
           cached.date == today, cached.definition != nil {
            completion(cached)
            return
        }

        let word = wordFor(Date())
        let off = offline[word]
        fetchDefinition(word) { def in
            var r = WordOfDay(date: today, word: word)
            r.phonetic = def?.phonetic
            r.partOfSpeech = def?.pos ?? off.map { posName($0.pos) }
            r.definition = def?.definition
            r.example = def?.example
            r.translation = off?.id
            if r.definition != nil, let data = try? JSONEncoder().encode(r) {
                UserDefaults.standard.set(data, forKey: cacheKey)   // hanya di-cache kalau berhasil
            }
            completion(r)
        }
    }

    // MARK: Definisi: Free Dictionary API, lalu Wiktionary kalau gagal / diblokir
    static func fetchDefinition(_ word: String, done: @escaping (DefInfo?) -> Void) {
        fetchFromDictionaryAPI(word) { r in
            if let r, r.definition != nil { done(r); return }
            fetchFromWiktionary(word, done: done)
        }
    }

    private static func request(_ urlString: String) -> URLRequest? {
        guard let url = URL(string: urlString) else { return nil }
        var req = URLRequest(url: url, timeoutInterval: 8)
        req.setValue("NotchIsland/1.0 (personal use)", forHTTPHeaderField: "User-Agent")
        return req
    }

    private static func fetchFromDictionaryAPI(_ word: String, done: @escaping (DefInfo?) -> Void) {
        guard let req = request("https://api.dictionaryapi.dev/v2/entries/en/\(word)") else { done(nil); return }
        URLSession.shared.dataTask(with: req) { data, _, _ in
            guard let data,
                  let arr = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]],
                  let entry = arr.first else { done(nil); return }

            var phonetic = entry["phonetic"] as? String
            if phonetic?.isEmpty != false, let ph = entry["phonetics"] as? [[String: Any]] {
                phonetic = ph.compactMap { $0["text"] as? String }.first(where: { !$0.isEmpty })
            }
            var pos: String?, definition: String?, example: String?
            if let meanings = entry["meanings"] as? [[String: Any]] {
                for m in meanings {
                    guard let defs = m["definitions"] as? [[String: Any]],
                          let d = defs.first?["definition"] as? String else { continue }
                    pos = m["partOfSpeech"] as? String
                    definition = d
                    example = defs.compactMap { $0["example"] as? String }.first
                    break
                }
            }
            done(definition == nil ? nil : (phonetic, pos, definition, example))
        }.resume()
    }

    private static func fetchFromWiktionary(_ word: String, done: @escaping (DefInfo?) -> Void) {
        guard let req = request("https://en.wiktionary.org/api/rest_v1/page/definition/\(word)") else { done(nil); return }
        URLSession.shared.dataTask(with: req) { data, _, _ in
            guard let data,
                  let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let en = root["en"] as? [[String: Any]] else { done(nil); return }
            for entry in en {
                guard let defs = entry["definitions"] as? [[String: Any]] else { continue }
                for d in defs {
                    guard let raw = d["definition"] as? String else { continue }
                    let text = stripHTML(raw)
                    if text.count < 6 || text.lowercased().hasPrefix("alternative") { continue }
                    var example: String?
                    if let ex = d["examples"] as? [String], let f = ex.first {
                        example = stripHTML(f)
                    } else if let pe = d["parsedExamples"] as? [[String: Any]], let f = pe.first?["example"] as? String {
                        example = stripHTML(f)
                    }
                    let pos = (entry["partOfSpeech"] as? String)?.lowercased()
                    done((nil, pos, text, example))
                    return
                }
            }
            done(nil)
        }.resume()
    }

    private static func stripHTML(_ s: String) -> String {
        var t = s.replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
        for (a, b) in [("&amp;", "&"), ("&quot;", "\""), ("&#39;", "'"), ("&lt;", "<"), ("&gt;", ">"), ("&nbsp;", " ")] {
            t = t.replacingOccurrences(of: a, with: b)
        }
        return t.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
