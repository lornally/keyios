> 经验教训: 还是要走rebase流程, merge流程虽然简洁, 但是很容易出问题.

### 查看alias
```sh
alias | grep git
```

### merge和rebase
* 如果merge, 那么主分支不要做任何commit, 否则merge就真的是merge, 而不是fast forward.
* 如果已经做了提交, 那么必须rebase.
所以有2套工作流程
1. 主分支不做任何事. 只做merge, 各个子分支rebase主分支.
2. 主分支rebase子分支, 子分支rebase主分支. 互相rebase, 永远没有冲突, 也没有主分支commit限制.
最终工作流程:
1. 不在主分支做任何事, doc也到doc分支去写, 没必要搞得这么束手束脚. 主分支只做2件事
   1. 操作worktree, 比如新建worktree
   2. rebase, 和各个分支rebase
2. 不再使用merge, 全都rebase, 大家都和主分支rebase. 没有问题.
   

### worktree核心操作

```sh
gwta /Users/X/keydog/fix # 直接新建分支, 不需要 -b, git会自己看着办

# 在合并之前, 看看代码状态
glog 

# 这个是建立在单次操作的基础上: fix分支刚刚grb过本分支
grb fix 
# 如果fix虽然grb过本分支, 但是, 本分支已经grb过别的分支了, 此时简洁操作: fix 是本分支的后代，直接 fast-forward
gmff fix
# 如果上面2个都不行, 最粗暴的 git reset --hard
grhh doc

# 再次check
glog

gwtrm fix # 删除fix worktree
```

### worktree 基础

```sh
gwt # 这个是基础 git worktree 的缩写
git worktree add -b pack /Users/X/keypack # 新建pack分支, 并检出为worktree
gwta -b fix /Users/X/keydog/fix
gwb fix /Users/X/keydog/fix  # alias gwb='git worktree add -b'
git worktree add /Users/bergman/X/keypack pack    # 新 worktree 切到 feature 分支
gwta /Users/bergman/X/keypack pack
git worktree remove /Users/bergman/X/keypack        # 删 worktree(分支还在)
gwtrm keypack # 直接删除分支名就可以了.
git worktree list                             # 列出所有
gwtls
git worktree move /Users/bergman/X/keydog_fix /Users/bergman/X/keyfix # 从keydog_fix 移动为 keyfix
gwtmv keydog_fix /Users/bergman/X/keyfix   # 源可以简写,目标是新位置必须完整路径
```

### 分支 源

```sh
# 在当前分支基础上创建并切换到新分支：
git checkout -b <新分支名>
gcb <新分支名>
gswc 新分支名
# 如果只想创建新分支但不切换过去：
git branch <新分支名>  
gb <新分支名>
# 新分支会以当前分支的最新提交作为起点，你当前分支上的所有改动（包括未提交的修改）都会带到新分支上。

# 切到某个已有分支
gsw 分支
gco 分支

# 切到某个远程分支
git checkout --track origin/seed
gco -t origin/seed
gct seed  # 自定义函数: gct() { git checkout -t "origin/$1" }

# 替换远程源
git remote set-url origin git@github.com:lornally/core2026.git
```

### 分支合并

```sh
# 在合并之前, 看看代码状态
glog 

# 这个是建立在单次操作的基础上: fix分支刚刚grb过本分支
grb fix 
# 如果fix虽然grb过本分支, 但是, 本分支已经grb过别的分支了.
grb 本分支 fix # 不对啊, 此时, 本分支并不会=fix
grb fix # 因此还要再补这个操作, 大家才能彻底对齐?
# 此时简洁操作: fix 是本分支的后代，直接 fast-forward
git merge --ff-only fix
gmff fix
```



### 修复和整理提交

```sh
# 暂存
git stash
gsta

# 使用暂存
git stash pop
gstp

# 回退并且丢弃所有修改
# 这个操作非常危险, 尽量不要用, 直接soft回退更合适.
git reset --hard HEAD~1      # 回到 d677705，丢弃 merge commit
grhh @~  # 等价与@^
# 这个操作是把fix放到main的后面了, 因此如果main有临时提交就不合理, 此时rebase更为合理.
git cherry-pick 5ce3e2a      # 把 fix 的提交拿过来
gcp 5ce3e2a
# 回退, 但是把提交弹回工作区
git reset HEAD~1
grh @~2
# 快捷操作
alias gr1=grh @~1


# 合并最近3次提交
# 1. 启动交互式变基，操作最近3次提交
git rebase -i HEAD~3
grbi @~3
# 全部合并到最旧的提交（保留第一次提交的 message） 将后面两个 pick 改成 squash（或简写 s）：
pick abc1234 第一次提交信息
squash def5678 第二次提交信息
squash ghi9012 第三次提交信息

# 合并提交之后, 主分支的处理
# 例如 doc分支做了gc!
git branch -f seed doc

# 因为worktree占用, 所以要去seed目录
grb doc # 这个是最安全的, git会丢弃无用提交.  但是, 有的时候会失效? 为什么? 有时候很好, 有的时候就会冲突为啥?
git reset --hard doc
grhh doc

```


### 拉取
```sh
# 拉取对应的远程分支
ggl


```