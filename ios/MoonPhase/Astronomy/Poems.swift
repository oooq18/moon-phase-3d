import Foundation

struct Poem: Identifiable, Decodable, Equatable {
    let id: String
    let text: String
    let author: String
    let phases: [String]
    let core: Bool
    let midAutumn: Bool
}

final class PoemLibrary {
    static let shared = PoemLibrary()

    let poems: [Poem]

    private init() {
        if let url = Bundle.main.url(forResource: "poems", withExtension: "json"),
           let data = try? Data(contentsOf: url),
           let decoded = try? JSONDecoder().decode([Poem].self, from: data),
           !decoded.isEmpty {
            poems = decoded
        } else {
            poems = PoemLibrary.fallback
        }
    }

    /// Real, public-domain lines used only if the bundled catalog cannot load.
    private static let fallback: [Poem] = [
        Poem(id: "zhangjiuling-haishang", text: "海上生明月，天涯共此时", author: "张九龄", phases: ["满月"], core: true, midAutumn: true),
        Poem(id: "libai-chuangqian", text: "床前明月光，疑是地上霜", author: "李白", phases: ["满月"], core: true, midAutumn: false),
        Poem(id: "sushi-jiyou", text: "明月几时有，把酒问青天", author: "苏轼", phases: ["满月"], core: true, midAutumn: true),
        Poem(id: "liuyong-canxue", text: "今宵酒醒何处，杨柳岸晓风残月", author: "柳永", phases: ["残月"], core: true, midAutumn: false),
        Poem(id: "baijuyi-chusan", text: "可怜九月初三夜，露似真珠月似弓", author: "白居易", phases: ["蛾眉月"], core: true, midAutumn: false),
        Poem(id: "zhangji-yueluo", text: "月落乌啼霜满天，江枫渔火对愁眠", author: "张继", phases: ["残月"], core: true, midAutumn: false),
        Poem(id: "wangwei-songjian", text: "明月松间照，清泉石上流", author: "王维", phases: ["满月"], core: true, midAutumn: false),
        Poem(id: "libai-banlun", text: "峨眉山月半轮秋，影入平羌江水流", author: "李白", phases: ["上弦月"], core: true, midAutumn: false),
    ]

    func poems(forPhase phase: String) -> [Poem] {
        unique(poems.filter { $0.core && $0.phases.first == phase }, limit: 20)
    }

    func poems(forPair first: String, _ second: String) -> [Poem] {
        let ordered = poems.enumerated().map { index, poem -> (poem: Poem, index: Int, score: Int, tie: UInt32) in
            let score = relevance(poem, first) * 5 + relevance(poem, second) * 3
            return (poem, index, score, tieHash("\(first)|\(second)|\(poem.id)"))
        }
        .sorted { left, right in
            if left.score != right.score { return left.score > right.score }
            if left.tie != right.tie { return left.tie < right.tie }
            return left.index < right.index
        }
        .map(\.poem)
        return unique(ordered, limit: 10)
    }

    func midAutumnPoems() -> [Poem] {
        poems.filter(\.midAutumn)
    }

    func pick(forPhase phase: String, avoiding text: String?) -> Poem? {
        pick(from: poems(forPhase: phase), avoiding: text)
    }

    func pick(forPair first: String, _ second: String, avoiding text: String?) -> Poem? {
        pick(from: poems(forPair: first, second), avoiding: text)
    }

    func pickMidAutumn(avoiding text: String?) -> Poem? {
        pick(from: midAutumnPoems(), avoiding: text)
    }

    private func pick(from list: [Poem], avoiding text: String?) -> Poem? {
        guard !list.isEmpty else { return nil }
        let pool: [Poem]
        if let text, list.contains(where: { $0.text != text }) {
            pool = list.filter { $0.text != text }
        } else {
            pool = list
        }
        return pool.randomElement()
    }

    private func unique(_ list: [Poem], limit: Int) -> [Poem] {
        var seen = Set<String>()
        var result: [Poem] = []
        for poem in list {
            guard !poem.text.isEmpty, !poem.text.contains("\n") else { continue }
            if seen.insert(poem.text).inserted {
                result.append(poem)
                if result.count == limit { break }
            }
        }
        return result
    }

    private func relevance(_ poem: Poem, _ phase: String) -> Int {
        guard let index = LunarEngine.phaseNames.firstIndex(of: phase) else { return 0 }
        var best = 0
        for tag in poem.phases {
            guard let tagIndex = LunarEngine.phaseNames.firstIndex(of: tag) else { continue }
            let distance = abs(tagIndex - index)
            let score = distance == 0 ? 8 : distance == 1 ? 4 : distance == 2 ? 2 : 0
            best = max(best, score)
        }
        return best
    }

    private func tieHash(_ value: String) -> UInt32 {
        var hash: UInt32 = 0x811C_9DC5
        for scalar in value.unicodeScalars {
            hash ^= UInt32(scalar.value & 0xFFFF)
            hash = hash &* 0x0100_0193
        }
        return hash
    }
}
