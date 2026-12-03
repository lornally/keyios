import SwiftUI

// ============================================================================
// 【摇一摇】—— 详情页撤销
// ============================================================================
// 放一个透明 VC 在窗口里当 first responder; 摇动时调回调。
// 编辑框/搜索框会抢 first responder, 它们结束后再抢回来。
// ============================================================================

struct 摇一摇: UIViewControllerRepresentable {
  let 动作: () -> Void

  func makeUIViewController(context: Context) -> 控制器 {
    let vc = 控制器()
    vc.动作 = 动作
    return vc
  }

  func updateUIViewController(_ vc: 控制器, context: Context) {
    vc.动作 = 动作
  }

  final class 控制器: UIViewController {
    var 动作: () -> Void = {}
    private var 文本在编辑 = false

    override var canBecomeFirstResponder: Bool { true }

    override func viewDidLoad() {
      super.viewDidLoad()
      view.backgroundColor = .clear
      view.isUserInteractionEnabled = false
      for 名 in [
        UITextField.textDidBeginEditingNotification,
        UITextView.textDidBeginEditingNotification,
      ] {
        NotificationCenter.default.addObserver(
          self, selector: #selector(文本开始), name: 名, object: nil)
      }
      for 名 in [
        UITextField.textDidEndEditingNotification,
        UITextView.textDidEndEditingNotification,
      ] {
        NotificationCenter.default.addObserver(
          self, selector: #selector(文本结束), name: 名, object: nil)
      }
    }

    override func viewDidAppear(_ animated: Bool) {
      super.viewDidAppear(animated)
      // 有输入框在编辑时别抢焦点, 否则刚进编辑的 TextField 会丢键盘。
      if !文本在编辑 { becomeFirstResponder() }
    }

    @objc private func 文本开始() {
      文本在编辑 = true
    }

    @objc private func 文本结束() {
      文本在编辑 = false
      DispatchQueue.main.async { self.becomeFirstResponder() }
    }

    override func motionEnded(_ motion: UIEvent.EventSubtype, with event: UIEvent?) {
      if motion == .motionShake { 动作() }
      super.motionEnded(motion, with: event)
    }
  }
}
