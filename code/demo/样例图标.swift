import Cat
import SwiftUI

/// B2 样例: 关键词 → Cat.keywords → 图标名 → asset catalog → Image.
/// 生产上资源由 teadog 的 cat/部署/build.py 从 ios.yaml 全量导出;
/// 这里只放 3 个图标 (脑图 / 字母z / no8) 做可运行 demo.
struct 图标样例: View {
  private let 词们 = ["mm", "zz", "88"]

  var body: some View {
    HStack(spacing: 20) {
      ForEach(词们, id: \.self) { 词 in
        let 名 = Cat.keywords[词] ?? 词
        VStack(spacing: 8) {
          Image(名)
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
