import XCTest
import CatalogKit
import NyaaKit
@testable import SourceKit

final class SourceKitTests: XCTestCase {
    static func season(_ show: Show, _ number: Int, offset: Int) -> ShowSeason {
        let eps = (1...(show.episodes ?? 1)).map { ShowEpisode(number: $0, absolute: offset + $0) }
        return ShowSeason(media: show, number: number, episodeOffset: offset, episodes: eps)
    }

    static let frieren: ShowDetails = {
        let s1 = Show(id: 154587, title: "Frieren: Beyond Journey’s End", romaji: "Sousou no Frieren",
                      english: "Frieren: Beyond Journey’s End", synonyms: ["Frieren at the Funeral"], format: "TV",
                      status: "FINISHED", episodes: 28)
        let s2 = Show(id: 182255, title: "Frieren: Beyond Journey’s End Season 2", romaji: "Sousou no Frieren 2nd Season",
                      english: "Frieren: Beyond Journey’s End Season 2", format: "TV", status: "FINISHED", episodes: 10)
        return ShowDetails(show: s1, seasons: [season(s1, 1, offset: 0), season(s2, 2, offset: 28)])
    }()

    static let aot: ShowDetails = {
        let s1 = Show(id: 16498, title: "Attack on Titan", romaji: "Shingeki no Kyojin", english: "Attack on Titan",
                      format: "TV", status: "FINISHED", episodes: 25)
        let s4 = Show(id: 110277, title: "Attack on Titan Final Season", romaji: "Shingeki no Kyojin: The Final Season",
                      english: "Attack on Titan Final Season", format: "TV", status: "FINISHED", episodes: 16)
        return ShowDetails(show: s1, seasons: [season(s1, 1, offset: 0), season(s4, 2, offset: 25)])
    }()

    func match(_ name: String, _ d: ShowDetails, _ s: Int, _ e: Int) -> SourceMatcher.Match? {
        let season = d.seasons[s - 1]
        return SourceMatcher.match(name, details: d, season: season, episode: season.episodes[e - 1])
    }

    func testMatchesSeasonAndEpisode() {
        let f = Self.frieren
        XCTAssertNotNil(match("[SubsPlease] Sousou no Frieren - 05 (1080p) [8E3F8FA5].mkv", f, 1, 5))
        XCTAssertNil(match("[SubsPlease] Sousou no Frieren - 05 (1080p) [8E3F8FA5].mkv", f, 2, 5))
        XCTAssertNil(match("[SubsPlease] Sousou no Frieren - 06 (1080p) [8E3F8FA5].mkv", f, 1, 5))
        XCTAssertNotNil(match("[SubsPlease] Sousou no Frieren S2 - 05 (1080p) [6AAEC79A].mkv", f, 2, 5))
        XCTAssertNil(match("[SubsPlease] Sousou no Frieren S2 - 05 (1080p) [6AAEC79A].mkv", f, 1, 5))
        XCTAssertNotNil(match("[Erai-raws] Sousou no Frieren 2nd Season - 05 [1080p CR WEB-DL AVC AAC][MultiSub][42940134]", f, 2, 5))
        XCTAssertNotNil(match("[Yameii] Frieren: Beyond Journey's End - S02E05 [English Dub] [CR WEB-DL 1080p H264 AAC] [0564F2F3] (Sousou no Frieren Season 2 | S2)", f, 2, 5))
        // Counted from the start of the show.
        XCTAssertNotNil(match("[Group] Sousou no Frieren - 33 [1080p].mkv", f, 2, 5))
        XCTAssertNil(match("[SubsPlease] Spy x Family - 05 (1080p).mkv", f, 1, 5))
    }

    func testMatchesBatches() {
        let f = Self.frieren
        let batch = match("[SubsPlease] Sousou no Frieren (01-28) (1080p) [Batch]", f, 1, 5)
        XCTAssertEqual(batch?.isBatch, true)
        XCTAssertNil(match("[SubsPlease] Sousou no Frieren (01-28) (1080p) [Batch]", f, 2, 5))
        XCTAssertNotNil(match("[Judas] Sousou no Frieren (Season 2) [1080p][HEVC x265 10bit][Multi-Subs] (Batch)", f, 2, 3))
        XCTAssertNotNil(match("[Judas] Sousou no Frieren [BD 1080p][HEVC x265 10bit][Dual-Audio][Multi-Subs] (Batch)", f, 1, 9))
    }

    func testRejectsSideStories() {
        let a = Self.aot
        XCTAssertNotNil(match("[Commie] Shingeki no Kyojin - 05 [E0567907].mkv", a, 1, 5))
        XCTAssertNil(match("[Erai-raws] Shingeki no Kyojin OAD - 05 [720p][Multiple Subtitle][E132256F].mkv", a, 1, 5))
        XCTAssertNotNil(match("[Erai-raws] Shingeki no Kyojin - The Final Season - 05 [1080p][Multiple Subtitle].mkv", a, 2, 5))
        XCTAssertNil(match("[Erai-raws] Shingeki no Kyojin - The Final Season - 05 [1080p][Multiple Subtitle].mkv", a, 1, 5))
        XCTAssertNil(match("[Anime Time] Attack on Titan Movie 05 - The Last Attack [BD] [Dual Audio][1080p] [Batch]", a, 1, 5))
        XCTAssertNil(match("[Group] Shingeki no Kyojin OST [FLAC]", a, 1, 5))
    }

    func testMovie() {
        let m = Show(id: 21519, title: "Your Name.", romaji: "Kimi no Na wa.", english: "Your Name.", format: "MOVIE",
                     status: "FINISHED", episodes: 1)
        let d = ShowDetails(show: m, seasons: [Self.season(m, 1, offset: 0)])
        XCTAssertNotNil(match("[Judas] Kimi no Na wa. (Your Name.) [BD 2160p 4K UHD][HEVC x265 10bit][Dual-Audio]", d, 1, 1))
        XCTAssertNil(match("[Group] Kimi no Na wa Fan Edit - 05", d, 1, 1))
    }

    /// Uncensored adult releases are on Sukebei, not Nyaa.
    func testAdultShowsAlsoSearchSukebei() {
        let o = Show(id: 113417, title: "Overflow", romaji: "Overflow", english: "Overflow", format: "ONA",
                     status: "FINISHED", episodes: 8, isAdult: true)
        let d = ShowDetails(show: o, seasons: [Self.season(o, 1, offset: 0)])
        let qs = SourceFinder.queries(details: d, season: d.seasons[0], episode: d.seasons[0].episodes[7])
        XCTAssertEqual(qs.filter { !$0.adult }.map(\.text), qs.filter(\.adult).map(\.text))
        XCTAssertTrue(qs.filter(\.adult).allSatisfy { $0.category.id == "1_1" })
        XCTAssertTrue(qs.first.map { !$0.adult } ?? false, "the episode's own Nyaa search stays first")
        XCTAssertFalse(SourceFinder.queries(details: Self.frieren, season: Self.frieren.seasons[0],
                                            episode: Self.frieren.seasons[0].episodes[0]).contains(where: \.adult))
        XCTAssertNotNil(match("[HentaiHub] Overflow S01E08 1080p UNCENSORED OV WEB-DL AAC2.0 H.264 (English Dub)", d, 1, 8))
        XCTAssertNotNil(match("[Doomdos] - Overflow - 08 [Uncensored] [Dub] [1080p OV WEB-DL]", d, 1, 8))
        XCTAssertEqual(NyaaQuery(text: "Overflow", adult: true).url(base: NyaaClient.adultBaseURL, page: 1).host,
                       "sukebei.nyaa.si")
    }

    func testTraits() {
        let t = ReleaseTraits.parse("[Judas] Sousou no Frieren [BD 1080p][HEVC x265 10bit][Dual-Audio][Multi-Subs] (Batch)")
        XCTAssertEqual(t.resolution, 1080)
        XCTAssertEqual(t.codec, "HEVC")
        XCTAssertTrue(t.is10bit)
        XCTAssertEqual(t.source, "Blu-ray")
        XCTAssertTrue(t.dualAudio)
        XCTAssertTrue(t.multiSubs)
        XCTAssertEqual(t.labels, ["HEVC 10-bit", "Blu-ray", "Dual Audio", "Multi-Sub"])

        let w = ReleaseTraits.parse("[Erai-raws] Sousou no Frieren 2nd Season - 05 [1080p CR WEB-DL AVC AAC][MultiSub][42940134]")
        XCTAssertEqual(w.codec, "AVC")
        XCTAssertEqual(w.source, "Web")
        XCTAssertEqual(w.audio, "AAC")
        XCTAssertTrue(w.multiSubs)

        let d = ReleaseTraits.parse("[Yameii] Frieren - S02E05 [English Dub] [CR WEB-DL 1080p H264 AAC]")
        XCTAssertTrue(d.dubbed)
        XCTAssertFalse(d.dualAudio)
        XCTAssertEqual(ReleaseTraits.parse("Show - 01 [4K]").resolution, 2160)
        XCTAssertEqual(ReleaseTraits.parse("Show - 01 [1920x1080 AV1 OPUS]").resolution, 1080)
        XCTAssertEqual(ReleaseTraits.parse("Show - 01 [1920x1080 AV1 OPUS]").codec, "AV1")
    }

    func testScorePrefersResolutionAndDub() {
        let base = SourcePreferences(resolution: 1080)
        let r = ReleaseName.parse("x")
        func s(_ name: String, _ p: SourcePreferences = base, seeders: Int = 100) -> Double {
            SourceFinder.score(Self.result(name, seeders: seeders), release: r, traits: .parse(name), isBatch: false, prefs: p)
        }
        XCTAssertGreaterThan(s("A - 01 (1080p)"), s("A - 01 (720p)"))
        XCTAssertGreaterThan(s("A - 01 (720p)", SourcePreferences(resolution: 720)), s("A - 01 (1080p)", SourcePreferences(resolution: 720)))
        XCTAssertGreaterThan(s("A - 01 (1080p)"), s("A - 01 [English Dub] (1080p)"))
        XCTAssertGreaterThan(s("A - 01 [Dual Audio] (1080p)", SourcePreferences(preferDub: true)), s("A - 01 (1080p)", SourcePreferences(preferDub: true)))
    }

    func testConfidentPick() {
        func src(_ name: String, seeders: Int, batch: Bool = false) -> EpisodeSource {
            EpisodeSource(result: Self.result(name, seeders: seeders), release: ReleaseName.parse(name), traits: .parse(name),
                          isBatch: batch, score: 0)
        }
        let prefs = SourcePreferences()
        let good = src("[SubsPlease] A - 01 (1080p) [ABCD1234].mkv", seeders: 40)
        XCTAssertTrue(SourceFinder.isConfident(good, prefs: prefs, episodeSearched: false))
        XCTAssertTrue(SourceFinder.isConfident(src("[SubsPlease] A - 01 (1080p)", seeders: 12), prefs: prefs, episodeSearched: true))
        // Before the episode's own search answers: only a large single-episode swarm.
        XCTAssertFalse(SourceFinder.isConfident(src("[SubsPlease] A - 01 (1080p)", seeders: 12), prefs: prefs, episodeSearched: false))
        XCTAssertFalse(SourceFinder.isConfident(src("[Group] A (01-12) (1080p)", seeders: 200, batch: true), prefs: prefs,
                                                episodeSearched: false))
        XCTAssertFalse(SourceFinder.isConfident(src("[SubsPlease] A - 01 (1080p)", seeders: 3), prefs: prefs, episodeSearched: true))
        XCTAssertFalse(SourceFinder.isConfident(src("[SubsPlease] A - 01 (720p)", seeders: 100), prefs: prefs, episodeSearched: true))
        XCTAssertFalse(SourceFinder.isConfident(good, prefs: SourcePreferences(group: "Erai-raws"), episodeSearched: true))
        XCTAssertTrue(SourceFinder.isConfident(good, prefs: SourcePreferences(group: "SubsPlease"), episodeSearched: true))
        XCTAssertFalse(SourceFinder.isConfident(good, prefs: SourcePreferences(preferDub: true), episodeSearched: true))
    }

    static func result(_ title: String, seeders: Int) -> NyaaResult {
        let html = """
        <table class="torrent-list"><tbody><tr class="default">
        <td><a href="/?c=1_2" title="Anime - English-translated"></a></td>
        <td colspan="2"><a href="/view/1" title="\(title)">\(title)</a></td>
        <td class="text-center"><a href="/download/1.torrent"></a><a href="magnet:?xt=urn:btih:0123456789abcdef0123456789abcdef01234567"></a></td>
        <td class="text-center">1.0 GiB</td>
        <td class="text-center" data-timestamp="1700000000">2023-11-14 22:13</td>
        <td class="text-center">\(seeders)</td><td class="text-center">1</td><td class="text-center">10</td>
        </tr></tbody></table>
        """
        return try! NyaaParser.parse(html: html).results[0]
    }

    func testSeasonless() {
        XCTAssertEqual(ShowNames.seasonless("Sousou no Frieren 2nd Season"), "Sousou no Frieren")
        XCTAssertEqual(ShowNames.seasonless("Shingeki no Kyojin: The Final Season Part 2"), "Shingeki no Kyojin: The Final Season")
        XCTAssertEqual(ShowNames.seasonless("Mob Psycho 100 II"), "Mob Psycho 100")
        XCTAssertEqual(ShowNames.seasonless("Frieren: Beyond Journey’s End Season 2"), "Frieren: Beyond Journey’s End")
        XCTAssertEqual(SourceFinder.searchWords("Frieren: Beyond Journey’s End"), "Frieren Beyond Journey End")
        XCTAssertEqual(SourceFinder.searchWords("Kimetsu no Yaiba: Yuukaku-hen"), "Kimetsu no Yaiba Yuukaku hen")
    }

    func testQueries() {
        let f = Self.frieren
        let q2 = SourceFinder.queries(details: f, season: f.seasons[1], episode: f.seasons[1].episodes[4]).map(\.text)
        XCTAssertEqual(q2, ["Sousou no Frieren (05|33)", "Sousou no Frieren"])
        let q1 = SourceFinder.queries(details: f, season: f.seasons[0], episode: f.seasons[0].episodes[4]).map(\.text)
        XCTAssertEqual(q1, ["Sousou no Frieren 05", "Sousou no Frieren"])
    }

    func testFilePicker() {
        typealias F = EpisodeFilePicker.File
        let season = [
            F(index: 0, path: "[Judas] Frieren (Season 1)/[Judas] Sousou no Frieren - S01E01.mkv", length: 500),
            F(index: 1, path: "[Judas] Frieren (Season 1)/[Judas] Sousou no Frieren - S01E02.mkv", length: 500),
            F(index: 2, path: "[Judas] Frieren (Season 1)/Extras/[Judas] Sousou no Frieren - NCOP01.mkv", length: 50),
            F(index: 3, path: "[Judas] Frieren (Season 1)/[Judas] Sousou no Frieren - S01E05.mkv", length: 500),
            F(index: 4, path: "[Judas] Frieren (Season 1)/Fonts/arial.ttf", length: 5),
        ]
        XCTAssertEqual(EpisodeFilePicker.pick(season, season: 1, episode: 5, absolute: 5, seasonEpisodes: 28), 3)
        XCTAssertNil(EpisodeFilePicker.pick(season, season: 1, episode: 7, absolute: 7, seasonEpisodes: 28))

        let complete = [
            F(index: 0, path: "Show/Season 1/Show - 05.mkv", length: 500),
            F(index: 1, path: "Show/Season 2/Show - 05.mkv", length: 500),
            F(index: 2, path: "Show/Season 2/Show - NCED.mkv", length: 50),
        ]
        XCTAssertEqual(EpisodeFilePicker.pick(complete, season: 2, episode: 5, absolute: 33, seasonEpisodes: 10), 1)

        let absolute = (1...40).map { F(index: $0, path: "Show/[Grp] Show - \(String(format: "%02d", $0)) [1080p].mkv", length: 500) }
        XCTAssertEqual(EpisodeFilePicker.pick(absolute, season: 2, episode: 5, absolute: 33, seasonEpisodes: 10), 33)

        let unnumbered = ["Opening Night", "The Long Road", "Coda"].enumerated().map {
            F(index: $0.offset, path: "Pack/\($0.offset + 1). \($0.element).mkv", length: 500)
        }
        XCTAssertEqual(EpisodeFilePicker.pick(unnumbered.reversed(), season: 1, episode: 2, absolute: 2, seasonEpisodes: 3), 1)

        let movie = [F(index: 0, path: "M/sample.mkv", length: 10), F(index: 1, path: "M/Movie.mkv", length: 9000)]
        XCTAssertEqual(EpisodeFilePicker.pick(movie, season: 1, episode: 1, absolute: 1, seasonEpisodes: 1, isMovie: true), 1)
    }

    // MARK: OVAs and specials

    static let nukitashiTV = Show(id: 174188, title: "Nukitashi THE ANIMATION", romaji: "Nukitashi THE ANIMATION",
                                  english: "Nukitashi THE ANIMATION", format: "TV", status: "FINISHED", episodes: 11, isAdult: true)
    /// AniList files the OVAs as an entry of their own, named with "OVAs", which no release uses.
    static func nukitashiOVA(parent: Bool = true) -> ShowDetails {
        let ova = Show(id: 194712, title: "Nukitashi THE ANIMATION OVAs", romaji: "Nukitashi THE ANIMATION OVAs",
                       format: "OVA", status: "FINISHED", episodes: 4, isAdult: true)
        return ShowDetails(show: ova, seasons: [season(ova, 1, offset: 0)], parent: parent ? nukitashiTV : nil)
    }

    func testSpecialReleaseNames() {
        let a = ReleaseName.parse("[Raze] Nukitashi The Animation - Specials 01-02 (BD) x265 10bit 1080p 143.8561fps")
        XCTAssertEqual(a.title, "Nukitashi The Animation")
        XCTAssertTrue(a.isSpecial)
        XCTAssertEqual(a.episode, 1)
        XCTAssertEqual(a.lastEpisode, 2)

        let b = ReleaseName.parse("[Zemblanity] Nukitashi THE ANIMATION - S00E01-E04 (BD 1080p AV1 Opus)")
        XCTAssertTrue(b.isSpecial)
        XCTAssertEqual(b.season, 0)
        XCTAssertEqual(b.lastEpisode, 4)

        let c = ReleaseName.parse("[anon] Nukitashi Specials 03-04 (BD 1080p AVC FLAC) | ぬきたし EX 03-04")
        XCTAssertEqual(c.title, "Nukitashi")
        XCTAssertEqual(c.episode, 3)
        XCTAssertEqual(c.lastEpisode, 4)

        let d = ReleaseName.parse("[Hentai] Nukitashi the Animation - (11 EPs + 4 OVA) (BDRip 1080p) (Batch)")
        XCTAssertEqual(d.title, "Nukitashi the Animation")
        XCTAssertFalse(d.isSpecial)
        XCTAssertTrue(d.includesSpecials)

        let e = ReleaseName.parse("[Erai-raws] Shingeki no Kyojin OAD - 05 [720p][Multiple Subtitle][E132256F].mkv")
        XCTAssertEqual(e.title, "Shingeki no Kyojin")
        XCTAssertTrue(e.isSpecial)
        XCTAssertEqual(e.episode, 5)

        XCTAssertTrue(ReleaseName.parse("[Group] Show S01 + OVA [1080p]").includesSpecials)
        XCTAssertFalse(ReleaseName.parse("[Group] Show S01 + OVA [1080p]").isSpecial)
        XCTAssertTrue(ReleaseName.parse("[Group] Show (OVA) [1080p]").isSpecial)
        XCTAssertEqual(ReleaseName.parse("[Group] Show OVA [1080p]").title, "Show")
        XCTAssertEqual(ReleaseName.parse("[Group] Show - SP2 [1080p].mkv").episode, 2)
        // A name that starts with the word isn't a special.
        XCTAssertFalse(ReleaseName.parse("[Group] Special 7 - 05 [1080p]").isSpecial)
        XCTAssertFalse(ReleaseName.parse("[SubsPlease] Spy x Family - 05 (1080p)").isSpecial)
    }

    func testMatchesSpecialsUnderTheSeriesName() {
        for d in [Self.nukitashiOVA(), Self.nukitashiOVA(parent: false)] {
            XCTAssertEqual(match("[Raze] Nukitashi The Animation - Specials 01-02 (BD) x265 10bit 1080p", d, 1, 2)?.isBatch, true)
            XCTAssertNil(match("[Raze] Nukitashi The Animation - Specials 01-02 (BD) x265 10bit 1080p", d, 1, 3))
            XCTAssertNotNil(match("[Zemblanity] Nukitashi THE ANIMATION - S00E01-E04 (BD 1080p AV1 Opus)", d, 1, 3))
            XCTAssertNotNil(match("[anon] Nukitashi Specials 03-04 (BD 1080p AVC FLAC) | ぬきたし EX 03-04", d, 1, 4))
            XCTAssertEqual(match("[Hentai] Nukitashi the Animation - (11 EPs + 4 OVA) (BDRip 1080p) (Batch)", d, 1, 1)?.isBatch, true)
            // The series' own releases aren't the OVAs.
            XCTAssertNil(match("Nukitashi the Animation S01 1080p BluRay Dual-Audio Opus 2.0 x265-StaFer", d, 1, 1))
            XCTAssertNil(match("[ToonsHub] NUKITASHI THE ANIMATION S01E01 1080p UNCENSORED CTHP WEB-DL", d, 1, 1))
            XCTAssertNil(match("[denisplay] Nukitashi The Animation - 01 [1080p] [AV1]", d, 1, 1))
            XCTAssertNil(match("[Hentai] Nukitashi the Animation (BD 1080p Opus 2.0 x265) [Dual Audio] (Batch)", d, 1, 1))
        }
        // And the series doesn't take its specials for episodes.
        let tv = ShowDetails(show: Self.nukitashiTV, seasons: [Self.season(Self.nukitashiTV, 1, offset: 0)])
        XCTAssertNil(match("[Raze] Nukitashi The Animation - Specials 01-02 (BD) x265 10bit 1080p", tv, 1, 1))
        XCTAssertNil(match("[Zemblanity] Nukitashi THE ANIMATION - S00E01-E04 (BD 1080p AV1 Opus)", tv, 1, 1))
        XCTAssertNotNil(match("[Hentai] Nukitashi the Animation - (11 EPs + 4 OVA) (BDRip 1080p) (Batch)", tv, 1, 5))
    }

    /// An OVA series under a name of its own plays from releases under that name.
    func testOVASeriesWithItsOwnName() {
        let h = Show(id: 777, title: "Hellsing Ultimate", romaji: "Hellsing Ultimate", english: "Hellsing Ultimate",
                     format: "OVA", status: "FINISHED", episodes: 10)
        let d = ShowDetails(show: h, seasons: [Self.season(h, 1, offset: 0)])
        XCTAssertNotNil(match("[Group] Hellsing Ultimate - 03 [BD 1080p].mkv", d, 1, 3))
        XCTAssertNil(match("[Group] Hellsing Ultimate - 04 [BD 1080p].mkv", d, 1, 3))
        XCTAssertNotNil(match("[Group] Hellsing Ultimate (01-10) [BD 1080p]", d, 1, 3))
        let qs = SourceFinder.queries(details: d, season: d.seasons[0], episode: d.seasons[0].episodes[2]).map(\.text)
        XCTAssertEqual(qs, ["Hellsing Ultimate \(SourceFinder.specialWords)", "Hellsing Ultimate"])
    }

    /// A sequel's OVA isn't the first season's, and the other way round.
    func testSpecialsKeepToTheirSeason() {
        let s3 = ReleaseName.parse("[Erai-raws] Kono Subarashii Sekai ni Shukufuku wo! 3 - OVA 01 [1080p CR WEBRip HEVC EAC3][MultiSub][03309776]")
        XCTAssertEqual(s3.season, 3)
        XCTAssertEqual(s3.title, "Kono Subarashii Sekai ni Shukufuku wo!")
        XCTAssertEqual(ReleaseName.parse("[Erai-raws] Kono Subarashii Sekai ni Shukufuku wo! 2 - OVA [1080p].mkv").season, 2)
        XCTAssertEqual(ReleaseName.parse("[Anime Time] Kaguya Sama - Love Is War Season 02 OVA [1080p][HEVC 10bit x265]").season, 2)
        XCTAssertTrue(ReleaseName.parse("[SubsPlease] Mushoku Tensei S2 - OVA [1080p]").isSpecial)
        XCTAssertEqual(ShowNames.seasonNumber("Kono Subarashii Sekai ni Shukufuku wo! 2"), 2)
        XCTAssertEqual(ShowNames.seasonNumber("Kaguya-sama: Love is War Season 2"), 2)
        XCTAssertNil(ShowNames.seasonNumber("Mob Psycho 100"))

        func konosuba(_ parentTitle: String) -> ShowDetails {
            let ova = Show(id: 1, title: "Kono Subarashii Sekai ni Shukufuku wo! OVA", romaji: "Kono Subarashii Sekai ni Shukufuku wo! OVA",
                           format: "OVA", status: "FINISHED", episodes: 1)
            let parent = Show(id: 2, title: parentTitle, romaji: parentTitle, format: "TV", status: "FINISHED", episodes: 10)
            return ShowDetails(show: ova, seasons: [Self.season(ova, 1, offset: 0)], parent: parent)
        }
        let first = konosuba("Kono Subarashii Sekai ni Shukufuku wo!")
        XCTAssertNotNil(match("[Erai-raws] Kono Subarashii Sekai ni Shukufuku wo! - OVA [1080p][Multiple Subtitle].mkv", first, 1, 1))
        XCTAssertNil(match("[Erai-raws] Kono Subarashii Sekai ni Shukufuku wo! 2 - OVA [1080p][Multiple Subtitle].mkv", first, 1, 1))
        XCTAssertNil(match("[Erai-raws] Kono Subarashii Sekai ni Shukufuku wo! 3 - OVA 01 [1080p CR WEBRip HEVC EAC3]", first, 1, 1))
        XCTAssertNil(match("[Foxtrot] Kono Subarashii Sekai ni Shukufuku wo! S2 + OVA [BD 1080p FLAC]", first, 1, 1))
        let second = konosuba("Kono Subarashii Sekai ni Shukufuku wo! 2")
        XCTAssertNotNil(match("[Erai-raws] Kono Subarashii Sekai ni Shukufuku wo! 2 - OVA [1080p][Multiple Subtitle].mkv", second, 1, 1))
        XCTAssertNil(match("[Erai-raws] Kono Subarashii Sekai ni Shukufuku wo! 3 - OVA 01 [1080p CR WEBRip HEVC EAC3]", second, 1, 1))
    }

    func testSpecialQueriesDropTheFormatWord() {
        let d = Self.nukitashiOVA()
        let qs = SourceFinder.queries(details: d, season: d.seasons[0], episode: d.seasons[0].episodes[0])
        let nyaa = qs.filter { !$0.adult }.map(\.text)
        XCTAssertEqual(nyaa, ["Nukitashi THE ANIMATION \(SourceFinder.specialWords)", "Nukitashi \(SourceFinder.specialWords)"])
        XCTAssertEqual(qs.filter(\.adult).count, nyaa.count, "adult, so Sukebei too")
        XCTAssertEqual(ShowNames.withoutSideMarker("Kaguya-sama wa Kokurasetai OVA"), "Kaguya-sama wa Kokurasetai")
        XCTAssertEqual(ShowNames.withoutSideMarker("Hellsing Ultimate"), "Hellsing Ultimate")
    }

    func testSpecialFilePicker() {
        typealias F = EpisodeFilePicker.File
        // The series with its OVAs: the OVA, not the series' episode of the same number.
        let complete = (1...11).map { F(index: $0, path: "[Hentai] Nukitashi (11 EPs + 4 OVA)/Nukitashi - \(String(format: "%02d", $0)).mkv", length: 500) }
            + (1...4).map { F(index: 20 + $0, path: "[Hentai] Nukitashi (11 EPs + 4 OVA)/OVA/Nukitashi OVA \($0).mkv", length: 400) }
        XCTAssertEqual(EpisodeFilePicker.pick(complete, season: 1, episode: 2, absolute: 2, seasonEpisodes: 4, special: true), 22)
        // Only the specials, numbered as season 0.
        let specials = (1...4).map { F(index: $0, path: "Nukitashi S00/Nukitashi THE ANIMATION - S00E0\($0).mkv", length: 400) }
        XCTAssertEqual(EpisodeFilePicker.pick(specials, season: 1, episode: 3, absolute: 3, seasonEpisodes: 4, special: true), 3)
        // Only the specials, numbered plainly.
        let plain = (1...2).map { F(index: $0, path: "[Raze] Nukitashi - Specials 01-02/[Raze] Nukitashi - 0\($0).mkv", length: 400) }
            + [F(index: 9, path: "[Raze] Nukitashi - Specials 01-02/NCOP.mkv", length: 50)]
        XCTAssertEqual(EpisodeFilePicker.pick(plain, season: 1, episode: 2, absolute: 2, seasonEpisodes: 4, special: true), 2)
    }

    static let kaguya: ShowDetails = {
        let s1 = Show(id: 101921, title: "Kaguya-sama: Love is War", romaji: "Kaguya-sama wa Kokurasetai: Tensaitachi no Renai Zunousen",
                      english: "Kaguya-sama: Love is War", synonyms: ["Kaguya-sama wa Kokurasetai: Tensai-tachi no Renai Zunousen"],
                      format: "TV", status: "FINISHED", episodes: 12)
        let s2 = Show(id: 112641, title: "Kaguya-sama: Love is War?", romaji: "Kaguya-sama wa Kokurasetai?: Tensaitachi no Renai Zunousen",
                      english: "Kaguya-sama: Love is War?", synonyms: ["Kaguya-sama wa Kokurasetai: Tensai-tachi no Renai Zunousen 2"],
                      format: "TV", status: "FINISHED", episodes: 12)
        let s3 = Show(id: 125367, title: "Kaguya-sama: Love is War -Ultra Romantic-", romaji: "Kaguya-sama wa Kokurasetai: Ultra Romantic",
                      english: "Kaguya-sama: Love is War -Ultra Romantic-", synonyms: ["Kaguya-sama wa Kokurasetai 3rd Season"],
                      format: "TV", status: "FINISHED", episodes: 13)
        return ShowDetails(show: s1, seasons: [season(s1, 1, offset: 0), season(s2, 2, offset: 12), season(s3, 3, offset: 24)])
    }()

    /// A bare series name is the first season, and releases that drop the subtitle are searched for.
    func testBareSeriesNameIsTheFirstSeason() {
        let k = Self.kaguya
        let bare = "[HorribleSubs] Kaguya-sama wa Kokurasetai - 05 [1080p].mkv"
        XCTAssertNotNil(match(bare, k, 1, 5))
        XCTAssertNil(match(bare, k, 3, 5))
        XCTAssertNotNil(match("[SubsPlease] Kaguya-sama wa Kokurasetai S3 - 05 (1080p) [2A95851B].mkv", k, 3, 5))
        XCTAssertNotNil(match("[Erai-raws] Kaguya-sama wa Kokurasetai - Ultra Romantic - 05 [1080p][Multiple Subtitle].mkv", k, 3, 5))
        XCTAssertNil(match("[Erai-raws] Kaguya-sama wa Kokurasetai - Ultra Romantic - 05 [1080p][Multiple Subtitle].mkv", k, 1, 5))
        XCTAssertNotNil(match("[HorribleSubs] Kaguya-sama wa Kokurasetai S2 - 05 [1080p].mkv", k, 2, 5))
        let q1 = SourceFinder.queries(details: k, season: k.seasons[0], episode: k.seasons[0].episodes[4]).map(\.text)
        XCTAssertTrue(q1.contains("Kaguya sama wa Kokurasetai 05"), "\(q1)")
        let q3 = SourceFinder.queries(details: k, season: k.seasons[2], episode: k.seasons[2].episodes[4]).map(\.text)
        XCTAssertTrue(q3.contains("Kaguya sama wa Kokurasetai (05|29)"), "\(q3)")
        XCTAssertEqual(q3.first, "Kaguya sama wa Kokurasetai Ultra Romantic (05|29)", "the season's own name stays first")
    }

    /// Another series that shares the name, a compilation and a one-file recap aren't the season.
    func testRejectsOtherSeriesAndRecaps() {
        let sg = Show(id: 9253, title: "Steins;Gate", romaji: "Steins;Gate", english: "Steins;Gate", format: "TV", status: "FINISHED", episodes: 24)
        let steins = ShowDetails(show: sg, seasons: [Self.season(sg, 1, offset: 0)])
        XCTAssertNil(match("[MTBB] Steins;Gate 0 (BD 1080p) | Steins;Gate Zero S1", steins, 1, 1))
        XCTAssertNotNil(match("[MTBB] Steins;Gate S1 (BD 1080p)", steins, 1, 1))
        XCTAssertNotNil(match("[SubsPlease] Steins;Gate - 12 (1080p).mkv", steins, 1, 12))

        let mob = Show(id: 21507, title: "Mob Psycho 100", romaji: "Mob Psycho 100", format: "TV", status: "FINISHED", episodes: 12)
        XCTAssertNotNil(match("[Group] Mob Psycho 100 - 05 [1080p].mkv", ShowDetails(show: mob, seasons: [Self.season(mob, 1, offset: 0)]), 1, 5))

        let csm = Show(id: 127230, title: "Chainsaw Man", romaji: "Chainsaw Man", english: "Chainsaw Man", format: "TV", status: "FINISHED", episodes: 12)
        let chainsaw = ShowDetails(show: csm, seasons: [Self.season(csm, 1, offset: 0)])
        XCTAssertNil(match("[SubsPlease] Chainsaw Man - The Compilation - 01 (1080p) [39BF1CBB].mkv", chainsaw, 1, 1))
        XCTAssertNotNil(match("[SubsPlease] Chainsaw Man - 01 (1080p) [FE86A50F].mkv", chainsaw, 1, 1))

        let j1 = Show(id: 113415, title: "Jujutsu Kaisen", romaji: "Jujutsu Kaisen", english: "Jujutsu Kaisen", format: "TV", status: "FINISHED", episodes: 24)
        let j2 = Show(id: 145064, title: "Jujutsu Kaisen Season 2", romaji: "Jujutsu Kaisen 2nd Season", english: "Jujutsu Kaisen Season 2",
                      format: "TV", status: "FINISHED", episodes: 23)
        let jjk = ShowDetails(show: j1, seasons: [Self.season(j1, 1, offset: 0), Self.season(j2, 2, offset: 24)])
        XCTAssertNil(match("[SubsPlease] Jujutsu Kaisen - Kaigyoku Gyokusetsu (1080p) [C891D2DC].mkv", jjk, 2, 5))
        XCTAssertNil(match("[SubsPlease] Jujutsu Kaisen 0 (1080p) [ABCD1234].mkv", jjk, 1, 1))
        XCTAssertEqual(match("[SubsPlease] Jujutsu Kaisen (25-47) (1080p) [Batch]", jjk, 2, 5)?.isBatch, true)
        XCTAssertEqual(match("[SubsPlease] Jujutsu Kaisen - 29 (1080p) [ECD3B6E7].mkv", jjk, 2, 5)?.isBatch, false)
    }

    static let reZero: ShowDetails = {
        let s1 = Show(id: 21355, title: "Re:ZERO -Starting Life in Another World-", romaji: "Re:Zero kara Hajimeru Isekai Seikatsu",
                      english: "Re:ZERO -Starting Life in Another World-", format: "TV", status: "FINISHED", episodes: 25)
        let s2 = Show(id: 108632, title: "Re:ZERO -Starting Life in Another World- Season 2", romaji: "Re:Zero kara Hajimeru Isekai Seikatsu 2nd Season",
                      english: "Re:ZERO -Starting Life in Another World- Season 2", format: "TV", status: "FINISHED", episodes: 13)
        let s2b = Show(id: 119661, title: "Re:ZERO -Starting Life in Another World- Season 2 Part 2",
                       romaji: "Re:Zero kara Hajimeru Isekai Seikatsu 2nd Season Part 2",
                       english: "Re:ZERO -Starting Life in Another World- Season 2 Part 2", format: "TV", status: "FINISHED", episodes: 12)
        let s3 = Show(id: 163134, title: "Re:ZERO -Starting Life in Another World- Season 3", romaji: "Re:Zero kara Hajimeru Isekai Seikatsu 3rd Season",
                      english: "Re:ZERO -Starting Life in Another World- Season 3", format: "TV", status: "FINISHED", episodes: 16)
        return ShowDetails(show: s1, seasons: [season(s1, 1, offset: 0), season(s2, 2, offset: 25), season(s2b, 3, offset: 38),
                                               season(s3, 4, offset: 50)])
    }()

    static let spyFamily: ShowDetails = {
        let s1 = Show(id: 140960, title: "SPY x FAMILY", romaji: "SPY×FAMILY", english: "SPY x FAMILY", format: "TV", status: "FINISHED", episodes: 12)
        let p2 = Show(id: 142838, title: "SPY x FAMILY Cour 2", romaji: "SPY×FAMILY Part 2", english: "SPY x FAMILY Cour 2",
                      format: "TV", status: "FINISHED", episodes: 13)
        let s2 = Show(id: 158927, title: "SPY x FAMILY Season 2", romaji: "SPY×FAMILY Season 2", english: "SPY x FAMILY Season 2",
                      format: "TV", status: "FINISHED", episodes: 12)
        return ShowDetails(show: s1, seasons: [season(s1, 1, offset: 0), season(p2, 2, offset: 12), season(s2, 3, offset: 25)])
    }()

    static let demonSlayer: ShowDetails = {
        let s1 = Show(id: 101922, title: "Demon Slayer: Kimetsu no Yaiba", romaji: "Kimetsu no Yaiba", english: "Demon Slayer: Kimetsu no Yaiba",
                      synonyms: ["KnY"], format: "TV", status: "FINISHED", episodes: 26)
        let s2 = Show(id: 142329, title: "Demon Slayer: Kimetsu no Yaiba Mugen Train Arc", romaji: "Kimetsu no Yaiba: Mugen Ressha-hen (TV)",
                      english: "Demon Slayer: Kimetsu no Yaiba Mugen Train Arc", synonyms: ["KnY 2", "Demon Slayer: Kimetsu no Yaiba season 2"],
                      format: "TV", status: "FINISHED", episodes: 7)
        let s3 = Show(id: 142329 + 1, title: "Demon Slayer: Kimetsu no Yaiba Entertainment District Arc", romaji: "Kimetsu no Yaiba: Yuukaku-hen",
                      english: "Demon Slayer: Kimetsu no Yaiba Entertainment District Arc", synonyms: ["KnY 2"],
                      format: "TV", status: "FINISHED", episodes: 11)
        return ShowDetails(show: s1, seasons: [season(s1, 1, offset: 0), season(s2, 2, offset: 26), season(s3, 3, offset: 33)])
    }()

    /// A title naming an entry counts that entry's episodes, even where releases counting the season on number it later.
    func testEntryNamedTitlesCountTheirOwnEpisodes() {
        let ds = Self.demonSlayer
        XCTAssertEqual(SourceMatcher.numbering(ds, ds.seasons[2]), SourceMatcher.Numbering(season: 2, offset: 7))
        XCTAssertNotNil(match("[SubsPlease] Kimetsu no Yaiba - Yuukaku-hen - 02 (1080p) [86B6939A].mkv", ds, 3, 2))
        XCTAssertNil(match("[SubsPlease] Kimetsu no Yaiba - Yuukaku-hen - 09 (1080p) [54F873EC].mkv", ds, 3, 2))
        XCTAssertNotNil(match("Demon.Slayer.Kimetsu.no.Yaiba.S02E09.1080p.WEB.H264", ds, 3, 2))
        XCTAssertNil(match("[Group] Kimetsu no Yaiba - Yuukaku-hen - 08 ~ 11 [1080p]", ds, 3, 2))
        XCTAssertEqual(match("[Erai-raws] Kimetsu no Yaiba - Yuukaku Hen - 01 ~ 11 [1080p][HEVC][BATCH]", ds, 3, 2)?.isBatch, true)
        // Past the arc's eleven, a number can only be counted on.
        XCTAssertNotNil(match("[Group] Kimetsu no Yaiba - Yuukaku-hen - 12 [1080p].mkv", ds, 3, 5))
    }

    /// A season AniList splits into parts is one season to releases, and the seasons after are numbered so.
    func testSeasonsSplitIntoParts() {
        let z = Self.reZero
        XCTAssertEqual(z.seasons.map { SourceMatcher.numbering(z, $0) }.map { [$0.season, $0.offset] }, [[1, 0], [2, 0], [2, 13], [3, 0]])
        // Season 2 Part 2 is S02E14 on.
        XCTAssertNotNil(match("[Group] Re Zero kara Hajimeru Isekai Seikatsu S02E14 [1080p].mkv", z, 3, 1))
        XCTAssertNil(match("[Group] Re Zero kara Hajimeru Isekai Seikatsu S02E14 [1080p].mkv", z, 2, 1))
        XCTAssertNotNil(match("[Erai-raws] Re Zero kara Hajimeru Isekai Seikatsu 2nd Season - 14 [1080p].mkv", z, 3, 1))
        XCTAssertNotNil(match("[Erai-raws] Re Zero kara Hajimeru Isekai Seikatsu 2nd Season Part 2 - 01 [1080p].mkv", z, 3, 1))
        XCTAssertNil(match("[Erai-raws] Re Zero kara Hajimeru Isekai Seikatsu 2nd Season - 01 [1080p].mkv", z, 3, 1))
        // Season 3 is S03, though it's the fourth entry.
        let s3 = "[LostYears] Re: ZERO, Starting Life in Another World - S03E02 (CR WEB-DL 1080p x264 E-AC-3)"
        XCTAssertNotNil(match(s3, z, 4, 2))
        XCTAssertNil(match(s3, z, 3, 2))
        XCTAssertNil(match("[FLE] Re ZERO Starting Life in Another World - S03 (WEB 1080p H.264 E-AC-3) [Dual Audio]", z, 3, 2))
        XCTAssertEqual(match("[FLE] Re ZERO Starting Life in Another World - S03 (WEB 1080p H.264 E-AC-3) [Dual Audio]", z, 4, 2)?.isBatch, true)
        XCTAssertEqual(match("[Judas] Re Zero kara Hajimeru Isekai Seikatsu S2 (01-25) [1080p] (Batch)", z, 3, 4)?.isBatch, true)
        XCTAssertTrue(SourceFinder.queries(details: z, season: z.seasons[2], episode: z.seasons[2].episodes[0]).map(\.text)
            .contains("Re Zero kara Hajimeru Isekai Seikatsu (01|14|39)"))

        let sf = Self.spyFamily
        XCTAssertEqual(sf.seasons.map { SourceMatcher.numbering(sf, $0) }.map { [$0.season, $0.offset] }, [[1, 0], [1, 12], [2, 0]])
        XCTAssertNotNil(match("[SubsPlease] Spy x Family - 13 (1080p) [ABCD1234].mkv", sf, 2, 1))
        XCTAssertNil(match("[SubsPlease] Spy x Family S2 - 01 (1080p) [ABCD1234].mkv", sf, 2, 1))
        XCTAssertNotNil(match("[SubsPlease] Spy x Family S2 - 01 (1080p) [ABCD1234].mkv", sf, 3, 1))
        XCTAssertNil(match("[SubsPlease] Spy x Family S2 (01-12) (1080p) [Batch]", sf, 2, 1))

        // A number below the season before is a part's ("To the Top 2" is the fourth season's second part).
        let hq = [("Haikyuu!!", "HAIKYU!!"), ("Haikyuu!! Second Season", "HAIKYU!! 2nd Season"),
                  ("Haikyuu!! Karasuno Koukou vs Shiratorizawa Gakuen Koukou", "HAIKYU!! 3rd Season"),
                  ("Haikyuu!! TO THE TOP", "HAIKYU!! TO THE TOP"), ("Haikyuu!! TO THE TOP 2", "HAIKYU!! TO THE TOP Part 2")]
            .enumerated().map { i, n in Show(id: i + 1, title: n.1, romaji: n.0, english: n.1, format: "TV", status: "FINISHED", episodes: 12) }
        let haikyuu = ShowDetails(show: hq[0], seasons: hq.enumerated().map { Self.season($1, $0 + 1, offset: $0 * 12) })
        XCTAssertEqual(haikyuu.seasons.map { SourceMatcher.numbering(haikyuu, $0) }.map { [$0.season, $0.offset] },
                       [[1, 0], [2, 0], [3, 0], [4, 0], [4, 12]])

        typealias F = EpisodeFilePicker.File
        let pack = (1...25).map { F(index: $0, path: "Re Zero S2/Re Zero kara Hajimeru Isekai Seikatsu S02E\(String(format: "%02d", $0)).mkv", length: 500) }
        let n3 = SourceMatcher.numbering(z, z.seasons[2])
        XCTAssertEqual(EpisodeFilePicker.pick(pack, season: n3.season, episode: 1, offset: n3.offset, absolute: 39, seasonEpisodes: 12), 14)
        let n2 = SourceMatcher.numbering(z, z.seasons[1])
        XCTAssertEqual(EpisodeFilePicker.pick(pack, season: n2.season, episode: 1, offset: n2.offset, absolute: 26, seasonEpisodes: 13), 1)
        // A pack of only the second part, numbered from 1.
        let part = (1...12).map { F(index: $0, path: "[Erai-raws] Re Zero 2nd Season Part 2 - 01 ~ 12/[Erai-raws] Re Zero kara Hajimeru Isekai Seikatsu 2nd Season Part 2 - \(String(format: "%02d", $0)).mkv", length: 500) }
        XCTAssertEqual(EpisodeFilePicker.pick(part, season: n3.season, episode: 3, offset: n3.offset, absolute: 41, seasonEpisodes: 12), 3)
        // The third season's pack doesn't hold the second's part 2.
        let third = (1...16).map { F(index: $0, path: "Re Zero S3/Re Zero S03E\(String(format: "%02d", $0)).mkv", length: 500) }
        XCTAssertNil(EpisodeFilePicker.pick(third, season: n3.season, episode: 2, offset: n3.offset, absolute: 40, seasonEpisodes: 12))
    }

    /// Hits Nyaa and Sukebei. Run with NYAA_LIVE=1.
    func testLiveSpecials() async throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["NYAA_LIVE"] == "1")
        let d = Self.nukitashiOVA()
        let season = d.seasons[0]
        let found = try await SourceFinder(nyaa: NyaaClient()).sources(for: d, season: season, episode: season.episodes[0],
                                                                     prefs: SourcePreferences())
        for src in found.prefix(8) { print(src.isBatch ? "batch" : "     ", src.result.seeders, src.result.title) }
        XCTAssertFalse(found.isEmpty)
    }

    /// Hits Nyaa. Run with NYAA_LIVE=1.
    func testLiveSources() async throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["NYAA_LIVE"] == "1")
        let finder = SourceFinder(nyaa: NyaaClient())
        let f = Self.frieren
        for (s, e) in [(1, 5), (2, 5)] {
            let season = f.seasons[s - 1]
            let found = try await finder.sources(for: f, season: season, episode: season.episodes[e - 1], prefs: SourcePreferences())
            print("S\(s)E\(e): \(found.count) sources")
            for src in found.prefix(8) {
                print(String(format: "  %6.1f", src.score), src.isBatch ? "batch" : "     ", src.result.seeders, src.result.title)
            }
            XCTAssertFalse(found.isEmpty)
            XCTAssertEqual(found.first?.traits.resolution, 1080)
        }
    }
}
