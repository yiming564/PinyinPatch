# Git 与版本发布

<a id="between-releases"></a>
## 日常开发

按相关性组织本地提交，使用英文[约定式提交](https://www.conventionalcommits.org/en/v1.0.0/)。标题包含类型、可选范围和短描述。

```text
feat(core): verify the active Pinyin profile
fix(panel): handle a moved executable
docs: explain logon task diagnostics
feat(api)!: remove the legacy result format
```

破坏性变更在类型或范围后加 `!` 或使用 `BREAKING CHANGE:` 页脚，并说明迁移方法。在[未发布变更](../CHANGELOG.md#unreleased)中按新增、变更、弃用、移除、修复、安全分组记录用户可感知的变化，省略空组。

<a id="proposing-a-version"></a>
## 提议版本

发布前检查上次发布以来的差异和更新日志。重要修复也可以单独发布。稳定接口按[语义化版本](https://semver.org/lang/zh-CN/)选择适用的最高增量。

| 变更 | 增量 | 从 1.4.2 升级到 |
| --- | --- | --- |
| 不兼容的公共接口变化 | 主版本 | 2.0.0 |
| 向后兼容的新功能或弃用 | 次版本 | 1.5.0 |
| 向后兼容的缺陷修复 | 修订号 | 1.4.3 |

首次发布根据成熟度选择开发阶段的 `0.y.z` 或接口稳定的 `1.0.0`。概括变更，说明现有版本、建议版本和理由，**询问用户并等待明确批准**。首次发布也适用。获批前不改变版本，不打标签，不推送，变更保留在 Unreleased，可继续本地工作。

<a id="releasing-an-approved-version"></a>
## 发布获批版本

1. 更新所有版本声明，把获批的日志条目放入带日期的章节，例如 `## 1.5.0 - YYYY-MM-DD`。顶部保留 `## Unreleased` 收录未发布或延期的变更。
2. 复核[架构决策](adrs/README.md)，在索引填写第一次发布的版本，运行检查并复核发布差异。
3. 将版本、更新日志和索引一起提交，例如 `chore(release): 1.5.0`。这条**发布提交**会冻结首次发布的 ADR。
4. 仅当分支顶端是引入或推进项目 SemVer 的获批发布提交时才推送。发布标签必须指向该提交。后续开发保留在本地，直至下一次获批的版本变更。
