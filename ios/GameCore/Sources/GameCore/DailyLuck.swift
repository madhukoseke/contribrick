/// Which luck seed each day uses, one letter per day from board 1: a to z, then A to Z. Computer players tried
/// every day, and this holds the first seed that gave them a quick start and a game of about
/// a minute.
///
/// Days that are already out must keep their letter. To add more days, run
/// `CURATE_DAILY=1 swift test -c release --filter printLuck` and append what it prints.
enum DailyLuck {
    static func pick(for number: Int) -> Int {
        guard (1...picks.count).contains(number) else { return 0 }
        return letters.firstIndex(of: picks[number - 1]) ?? 0
    }

    static let letters = Array("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ".utf8)

    /// Covers 1 December 2026 to 30 November 2029. Later days still work, just unchecked.
    static let picks = Array("""
        cacdbbcfcbbabgefaahwalabacaadajcbdcnabeacbbaadaaacibabhcbdbbaabaadaabaaadcaaaabahffaabacbaaadbaacbaa\
        bbacdcaabecbaababbacbaabbaacbbbgbcaaagcbfaaaeabaacajbbbeafabaacagacaaabaecdabbacceaeabcabacdcaaabbaa\
        dbcabccecaeaabhbabccagacvbaaaagcaeababaeaaadhcdabdaadaidgbcaaadbacajbebaIaaafdecafahaaaaaaffibbaakdb\
        fabaebapabbadfaacbcaaaecbaeddcbcaaaeacaadaabbaaaaachaagcacacdabcdeeaaabaababaadacaebbdabeacbcaaacbab\
        caaaacbbbaadcabaadbamcdaabhacbbchjaebcfaadaacbbcacbaacfefibadaaeaaabebbaaecdacbcbabbaeabddbbhaaacaab\
        gaaabbbabacbakbbccafaaeabaablbcbbaabacbbaabbaaaabaeadaaagdebacdaabdcbdaaaabbaabbahbabbabcbacabbbkaaa\
        gbaebcbbeabebdaacccbaeaodaadaaaacabagagaddcabaacbecbbebacaeabaaabaaadajbacacbaaebbiaacdbcehbbbaacbda\
        aabbababjbababcacbccaaaaaaaddgaagcfdahbadcdbdccdacbaadbccabaababacddfgbiaadcbbbdbacadcedcgabbabldddb\
        adafccacbdbcakfdagbdaaaaacahaaccgbbgcaaafodbaaadabbacdaaabbabfaacaaaabdbcfabddoafbcaaaababacaaaadbca\
        adeaaaadabaacaaaaccbbbgafdabcbaabaagbbbagbabcbakaaaccahmaabbbaefbabababbaaccaqbaabcaacbgcdaaabfeeaba\
        babcecabbedcagbbbacbabebaeeacfaibabedbaedabadabafgdbdbdbcakbacfabdaadaddabacaaecacebbaabcbbcccac
        """.utf8)
}
