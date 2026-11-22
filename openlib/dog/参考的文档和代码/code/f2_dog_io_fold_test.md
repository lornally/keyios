## f2_dog_io 折叠标记测试

### 本源依据

- 被测文件本源依据 → 见 `f2_dog_io.md` 顶部
- **系统分析SA.md §1.6.4 测试文件规范** (命名 + 配套 md + 运行约定)
- **形式综合论ap.md §任务的执行** (新功能验证属单元测试, 非回归测试)

### 测试目标

验证 `load_dog` 返回折叠标记、`Tab.__init__` 接收折叠标记后子节点正确隐藏。

### 测试用例

| 前置条件 | 操作 | 预期状态 |
|---------|------|---------|
| blood 有 A (含 A1, A2 儿子), B (叶子) | `save_dog(blood, fp, collapsed={a_id})` 写入含折叠标记的文件 | 文件含 `●` 前缀折叠标记 |
| 文件含折叠标记 | `load_dog(fp)` 返回 `(blood, file_collapsed)` | `file_collapsed` 非空 |
| Tab 接收 collapsed | `Tab(blood2, filepath=fp, collapsed=file_collapsed)` | A 的儿子 A1, A2 `isVisible()` = False; B `isVisible()` = True |

### 运行方式

```bash
python3 code/f2_dog_io_fold_test.py
```
