// The Liturgy of the Hours and the rosary: names, prayers and order. No interface here.
// The prayers are the traditional ones. The texts of the Hours are copyrighted translations,
// so those are only linked to.

var HOUR_KEYS = ["readings", "lauds", "terce", "sext", "none", "vespers", "compline"]
var HOUR_DEFAULTS = ["06:00", "07:00", "09:00", "12:00", "15:00", "18:00", "21:00"]
var HOUR_NAMES = {
    en: ["Office of Readings", "Lauds", "Terce", "Sext", "None", "Vespers", "Compline"],
    pt: ["Ofício das Leituras", "Laudes", "Terça", "Sexta", "Noa", "Vésperas", "Completas"]
}
var LABELS = {
    en: { hours: "LITURGY OF THE HOURS", rosary: "Rosary", next: "Next", back: "Back", restart: "Start again", done: "Finish",
          today: "Today", noHours: "Pick the hours to pray in Settings" },
    pt: { hours: "LITURGIA DAS HORAS", rosary: "Rosário", next: "Próxima", back: "Voltar", restart: "Recomeçar", done: "Concluir",
          today: "Hoje", noHours: "Escolha as horas em Settings" }
}
var PORTUGUESE_COUNTRIES = ["BR", "PT", "AO", "MZ", "CV", "GW", "ST", "TL"]

// choice: "auto", "en" or "pt". Automatic goes by the system's language, then by the country.
function language(choice, localeName, country) {
    if (choice === "en" || choice === "pt")
        return choice
    if (String(localeName || "").toLowerCase().startsWith("pt"))
        return "pt"
    return PORTUGUESE_COUNTRIES.includes(String(country || "").toUpperCase()) ? "pt" : "en"
}

// Today's text of an hour. The Portuguese site has one page for the whole day.
function hourLink(key, lang) {
    if (lang === "pt")
        return "https://liturgiadashoras.online/"
    return HOUR_KEYS.includes(key) ? "https://universalis.com/" + key + ".htm" : "https://universalis.com/"
}

// "7:05" or "07:05" → minutes after midnight, or -1.
function parseTime(text) {
    const m = /^\s*(\d{1,2}):(\d{2})\s*$/.exec(String(text))
    return m && Number(m[1]) < 24 && Number(m[2]) < 60 ? Number(m[1]) * 60 + Number(m[2]) : -1
}

// The hours prayed on the day of the date, in order of time. times: one "HH:MM" per HOUR_KEYS;
// a missing or broken one falls back to the usual time. off: keys not prayed.
function hoursOn(date, times, off, lang) {
    const names = HOUR_NAMES[lang] || HOUR_NAMES.en
    return HOUR_KEYS.map((key, i) => {
        const own = parseTime(times[i])
        const mins = own >= 0 ? own : parseTime(HOUR_DEFAULTS[i])
        return { key: key, name: names[i],
                 ms: new Date(date.getFullYear(), date.getMonth(), date.getDate(), Math.floor(mins / 60), mins % 60).getTime() }
    }).filter(h => !off.includes(h.key)).sort((a, b) => a.ms - b.ms)
}

var SET_KEYS = ["joyful", "sorrowful", "glorious", "luminous"]
var MYSTERIES = {
    en: {
        joyful: { name: "Joyful Mysteries", list: [["The Annunciation", "Lk 1:26-38"], ["The Visitation", "Lk 1:39-56"], ["The Nativity", "Lk 2:1-20"], ["The Presentation in the Temple", "Lk 2:22-38"], ["The Finding in the Temple", "Lk 2:41-52"]] },
        sorrowful: { name: "Sorrowful Mysteries", list: [["The Agony in the Garden", "Mt 26:36-46"], ["The Scourging at the Pillar", "Jn 19:1"], ["The Crowning with Thorns", "Mt 27:27-31"], ["The Carrying of the Cross", "Jn 19:17"], ["The Crucifixion and Death of Jesus", "Lk 23:33-46"]] },
        glorious: { name: "Glorious Mysteries", list: [["The Resurrection", "Mt 28:1-10"], ["The Ascension", "Acts 1:6-11"], ["The Descent of the Holy Spirit", "Acts 2:1-13"], ["The Assumption of Mary", "Lk 1:48-49"], ["The Coronation of Mary", "Rev 12:1"]] },
        luminous: { name: "Luminous Mysteries", list: [["The Baptism in the Jordan", "Mt 3:13-17"], ["The Wedding at Cana", "Jn 2:1-12"], ["The Proclamation of the Kingdom", "Mk 1:14-15"], ["The Transfiguration", "Lk 9:28-36"], ["The Institution of the Eucharist", "Lk 22:14-20"]] }
    },
    pt: {
        joyful: { name: "Mistérios Gozosos", list: [["A Anunciação do Anjo a Maria", "Lc 1,26-38"], ["A Visitação de Maria a Isabel", "Lc 1,39-56"], ["O Nascimento de Jesus", "Lc 2,1-20"], ["A Apresentação de Jesus no Templo", "Lc 2,22-38"], ["O Encontro de Jesus no Templo", "Lc 2,41-52"]] },
        sorrowful: { name: "Mistérios Dolorosos", list: [["A Agonia de Jesus no Horto", "Mt 26,36-46"], ["A Flagelação de Jesus", "Jo 19,1"], ["A Coroação de Espinhos", "Mt 27,27-31"], ["Jesus carrega a Cruz", "Jo 19,17"], ["A Crucificação e Morte de Jesus", "Lc 23,33-46"]] },
        glorious: { name: "Mistérios Gloriosos", list: [["A Ressurreição de Jesus", "Mt 28,1-10"], ["A Ascensão de Jesus ao Céu", "At 1,6-11"], ["A Vinda do Espírito Santo", "At 2,1-13"], ["A Assunção de Maria", "Lc 1,48-49"], ["A Coroação de Maria", "Ap 12,1"]] },
        luminous: { name: "Mistérios Luminosos", list: [["O Batismo de Jesus no Jordão", "Mt 3,13-17"], ["As Bodas de Caná", "Jo 2,1-12"], ["O Anúncio do Reino de Deus", "Mc 1,14-15"], ["A Transfiguração de Jesus", "Lc 9,28-36"], ["A Instituição da Eucaristia", "Lc 22,14-20"]] }
    }
}

// day: 0 is Sunday, as in Date.getDay().
function mysteriesFor(day) {
    return ["glorious", "joyful", "sorrowful", "glorious", "luminous", "sorrowful", "joyful"][day]
}

var PRAYERS = {
    en: {
        cross: ["Sign of the Cross", "In the name of the Father, and of the Son, and of the Holy Spirit. Amen."],
        creed: ["Apostles' Creed", "I believe in God, the Father almighty, Creator of heaven and earth, and in Jesus Christ, his only Son, our Lord, who was conceived by the Holy Spirit, born of the Virgin Mary, suffered under Pontius Pilate, was crucified, died and was buried; he descended into hell; on the third day he rose again from the dead; he ascended into heaven, and is seated at the right hand of God the Father almighty; from there he will come to judge the living and the dead. I believe in the Holy Spirit, the holy catholic Church, the communion of saints, the forgiveness of sins, the resurrection of the body, and life everlasting. Amen."],
        father: ["Our Father", "Our Father, who art in heaven, hallowed be thy name; thy kingdom come, thy will be done on earth as it is in heaven. Give us this day our daily bread, and forgive us our trespasses, as we forgive those who trespass against us; and lead us not into temptation, but deliver us from evil. Amen."],
        hail: ["Hail Mary", "Hail Mary, full of grace, the Lord is with thee; blessed art thou among women, and blessed is the fruit of thy womb, Jesus. Holy Mary, Mother of God, pray for us sinners, now and at the hour of our death. Amen."],
        glory: ["Glory Be", "Glory be to the Father, and to the Son, and to the Holy Spirit. As it was in the beginning, is now, and ever shall be, world without end. Amen."],
        fatima: ["Fatima Prayer", "O my Jesus, forgive us our sins, save us from the fires of hell; lead all souls to heaven, especially those most in need of thy mercy."],
        salve: ["Hail, Holy Queen", "Hail, holy Queen, Mother of mercy, our life, our sweetness and our hope. To thee do we cry, poor banished children of Eve; to thee do we send up our sighs, mourning and weeping in this valley of tears. Turn then, most gracious advocate, thine eyes of mercy toward us, and after this our exile show unto us the blessed fruit of thy womb, Jesus. O clement, O loving, O sweet Virgin Mary. Pray for us, O holy Mother of God, that we may be made worthy of the promises of Christ. Amen."]
    },
    pt: {
        cross: ["Sinal da Cruz", "Em nome do Pai, e do Filho, e do Espírito Santo. Amém."],
        creed: ["Creio", "Creio em Deus Pai todo-poderoso, criador do céu e da terra; e em Jesus Cristo, seu único Filho, nosso Senhor; que foi concebido pelo poder do Espírito Santo; nasceu da Virgem Maria; padeceu sob Pôncio Pilatos, foi crucificado, morto e sepultado; desceu à mansão dos mortos; ressuscitou ao terceiro dia; subiu aos céus; está sentado à direita de Deus Pai todo-poderoso, donde há de vir a julgar os vivos e os mortos. Creio no Espírito Santo, na santa Igreja Católica, na comunhão dos santos, na remissão dos pecados, na ressurreição da carne, na vida eterna. Amém."],
        father: ["Pai-Nosso", "Pai nosso que estais nos céus, santificado seja o vosso nome; venha a nós o vosso reino; seja feita a vossa vontade, assim na terra como no céu. O pão nosso de cada dia nos dai hoje; perdoai-nos as nossas ofensas, assim como nós perdoamos a quem nos tem ofendido; e não nos deixeis cair em tentação, mas livrai-nos do mal. Amém."],
        hail: ["Ave-Maria", "Ave Maria, cheia de graça, o Senhor é convosco; bendita sois vós entre as mulheres, e bendito é o fruto do vosso ventre, Jesus. Santa Maria, Mãe de Deus, rogai por nós, pecadores, agora e na hora da nossa morte. Amém."],
        glory: ["Glória ao Pai", "Glória ao Pai, e ao Filho, e ao Espírito Santo. Como era no princípio, agora e sempre. Amém."],
        fatima: ["Oração de Fátima", "Ó meu Jesus, perdoai-nos, livrai-nos do fogo do inferno, levai as almas todas para o céu e socorrei principalmente as que mais precisarem."],
        salve: ["Salve-Rainha", "Salve, Rainha, Mãe de misericórdia, vida, doçura e esperança nossa, salve! A vós bradamos, os degredados filhos de Eva; a vós suspiramos, gemendo e chorando neste vale de lágrimas. Eia, pois, advogada nossa, esses vossos olhos misericordiosos a nós volvei; e depois deste desterro mostrai-nos Jesus, bendito fruto do vosso ventre, ó clemente, ó piedosa, ó doce sempre Virgem Maria. Rogai por nós, santa Mãe de Deus, para que sejamos dignos das promessas de Cristo. Amém."]
    }
}

// Every prayer of a five-decade rosary in order: { prayer, decade (0-4, -1 outside them), n, of }.
var STEPS = (function() {
    const out = []
    const add = (prayer, decade, times) => {
        for (let n = 1; n <= times; ++n)
            out.push({ prayer: prayer, decade: decade, n: n, of: times })
    }
    add("cross", -1, 1)
    add("creed", -1, 1)
    add("father", -1, 1)
    add("hail", -1, 3)
    add("glory", -1, 1)
    for (let d = 0; d < 5; ++d) {
        add("father", d, 1)
        add("hail", d, 10)
        add("glory", d, 1)
        add("fatima", d, 1)
    }
    add("salve", -1, 1)
    add("cross", -1, 1)
    return out
})()

// What the Rosary tab shows at a step.
function rosaryStep(index, set, lang) {
    const i = Math.max(0, Math.min(STEPS.length - 1, index))
    const s = STEPS[i]
    const prayer = (PRAYERS[lang] || PRAYERS.en)[s.prayer]
    const group = (MYSTERIES[lang] || MYSTERIES.en)[set]
    const m = s.decade >= 0 ? group.list[s.decade] : null
    return { index: i, decade: s.decade, prayer: s.prayer, n: s.n, of: s.of, title: prayer[0], text: prayer[1],
             setName: group.name, mystery: m ? (s.decade + 1) + ". " + m[0] : "", verse: m ? m[1] : "" }
}

// How many of the decade's ten beads are prayed or being prayed at a step.
function beadsDone(index, decade) {
    const s = STEPS[Math.max(0, Math.min(STEPS.length - 1, index))]
    if (s.decade < 0)
        return index > STEPS.length / 2 ? 10 : 0
    if (s.decade !== decade)
        return s.decade > decade ? 10 : 0
    return s.prayer === "father" ? 0 : s.prayer === "hail" ? s.n : 10
}
