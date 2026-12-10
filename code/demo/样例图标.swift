import Cat
import SwiftUI

/// B2 样例: 关键词 → Cat.keywords → 图标名 → cat 包内的 asset catalog → Image.
/// 图标资源全部来自 cat (teadog 1.0.3+), 本目录不再自带 imageset.
struct 图标样例: View {
  private let 词们 = ["mm", "zz", "88", "星星"]

  var body: some View {
    HStack(spacing: 20) {
      ForEach(词们, id: \.self) { 词 in
        let 名 = Cat.keywords[词] ?? 词
        VStack(spacing: 8) {
          Image(名, bundle: CatAssets.bundle)
            .resizable()
            .frame(width: 64, height: 64)
          Text("\(词) → \(名)")
            .font(.caption)
        }
      }
    }
    .padding()
  }
}

#Preview {
  图标样例()
}
