

## 3 库开发

#### 3.1 设计

* key.yaml 这里可以增删关键字

```yaml
# key.yaml 
# 格式: 关键词 : 图标名
脑图: 脑图
mindmap: 脑图
mm: 脑图
```

* macos.yaml  
  * macos使用的图标, 他需要提供key.yaml里面的所有图标名对应的svg
  * 如果需要增加图标, 则需要修改本文件
  * 如果要为ios(或者你自己的xxxtheme)单独做一套, 则需要新建ios.yaml或者xxxtheme.yaml

```yaml
# macos.yaml 
# 格式: 图标名 : SVG
脑图: |
  <svg ...>...</svg>
方格旗右杆: |
  <svg ...>...</svg>
```



### 3.2 语言包开发

- python
  -  pip 包配置: `pyproject.toml` 
  - 调用方使用生成的 `cat/_data.py`
  - 相关文件: cat/python
- `swift
  -  调用方使用生成的 `Data.swift`;
  -  包描述 `Package.swift` 在**仓库根**, target 指到 `openlib/cat/swift/Sources/Cat`.
  - 相关文件: cat/swift
- 开发其他语言, 比如ruby
  - 类似范式, 添加ruby目录
  - 生成你需要的数据文件.
  - 写好对应的配置
  - `tools/build.py`(或者你提供的其他脚本) 生成数据文件

### 3.3 生成

```sh
# 改了 YAML 后跑 `` (需 pyyaml), 重新生成 `python/cat/_data.py` 和 `swift/Sources/Cat/Data.swift`. 两个数据文件入库, 消费方运行时不依赖 YAML .

python3 tools/build.py 
# 如果没装pyyaml, 那么要安装

# 打semver


```







### 4 设计理由

1. svg放一个文件, 是因为未来各个平台的svg可能不同, 甚至于不同的theme, svg都可能不同, 如果是散落的文件, 整体的维护就会非常痛苦, 所以我宁肯冗余他, 比如咱们的svg就是macos.yaml
   1. 由此, 关键字yaml和svgyaml要分开的.
2. 之前的改良格式是错误的:

```yaml
# 改良的格式是错的, svg:[key1, key2...]
脑图: [脑图, mindmap, mm]
# 不能保证keywords的唯一性

# 这个初始格式才是正确的格式:
脑图: 脑图
mindmap: 脑图
mm: 脑图
# 这个能保证key的唯一性. 
```


