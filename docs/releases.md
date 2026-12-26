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

1. 仅在用户批准后，在根目录创建或更新 `VERSION`。文件只有一行 `X.Y.Z`，不带 `v`。面板与 Core 的产品版本、包名均取自该值。首次发布前不创建此文件，开发构建显示 `Unreleased`。
2. 把获批的日志条目移到 `## X.Y.Z - YYYY-MM-DD` 章节，顶部保留 `## Unreleased`。在 [ADR 索引](adrs/README.md)填写首次发布的版本，检查是否还有未登记的决策。
3. 按[开发指南](development.md#准备环境)准备编译器，运行 `./eng/Build.ps1 -Target Package`。复核程序属性、ZIP 内容、安装和卸载、WinGet 清单、校验值及[实机验收](development.md#可选的实机验证)结果。提交版本、更新日志和索引，标题必须为 `chore(release): X.Y.Z`。这条发布提交会冻结首次发布的 ADR。
4. 确认工作区干净，用 `./eng/Verify-Release.ps1 -Tag vX.Y.Z` 检查发布提交。核对 `artifacts/release-notes.md`，确认内容对应本次变更。若发现问题，先在本地纠正并重新检查。
5. 仅当分支顶端是引入或推进项目 SemVer 的获批发布提交，才可为该提交创建 `vX.Y.Z` 标签并推送分支和标签。先核对远端与推送目标，禁止强制覆盖已有发布。后续开发保留在本地，直至下一次获批的版本变更。
6. 等待 GitHub Actions 完成。复查发布说明、安装包、两个 ZIP 及 `SHA256SUMS.txt`，下载后逐项核对校验值。工作流失败时查看失败步骤，不要假定发布成功。

<a id="winget"></a>
## WinGet 收录与更新

GitHub Release 发布后，使用该版的标签和已上传附件。安装程序可能包含构建时间等信息，同一份源码本地重编的摘要不能代替正式附件的摘要。不要修改已发布附件来迎合清单。

```powershell
$version = (Get-Content -Raw VERSION).Trim()
$dir = "artifacts/github-v$version"
gh release download "v$version" --dir $dir
./eng/New-WinGetManifest.ps1 -PackageDirectory $dir -RequireValidation
gh workflow run winget.yml --ref "v$version"
```

1. 本地脚本在验证文件版本、名称和 SHA-256 后渲染三个模板。检查 URL、安装范围、卸载标识以及 [WinGet 校验结果](https://learn.microsoft.com/windows/package-manager/package/repository)。
2. [WinGet 实测工作流](../.github/workflows/winget.yml) 使用一次性 GitHub 托管 Windows 环境。仅在测试机上临时启用本地清单安装，使用 WinGet 从发布页安装，检查两个 EXE 及系统卸载条目，再按产品标识移除。保留经验证的三个文件。日常使用无需在个人电脑上启用本地清单。
3. 获准提交时，先检查目标仓库是否已有同版本或待审核 PR，再把 `artifacts/winget/manifests/y/yiming564/PinyinPatch/<版本>/` 下的三个 YAML 文件按原有相对层级放入 `microsoft/winget-pkgs` 的分支，只提交对应版本的清单。按[首次提交清单](https://github.com/microsoft/winget-pkgs/blob/master/doc/FirstContribution.md)核对，保持每个 PR 一个版本。若需要签署 CLA，由贡献者本人处理。
4. 分别确认 PR 审核结果和 `winget show --id yiming564.PinyinPatch --exact --source winget` 返回的版本。PR 创建、审核合并和客户端可用是不同阶段。

## 自动检查

- [Windows CI](../.github/workflows/ci.yml) 在主分支推送、拉取请求或手动触发时进行 x64 构建、非交互测试、打包及隔离安装测试，保存产物 14 天。
- [发布工作流](../.github/workflows/release.yml) 只响应以 `v` 开头的标签。校验脚本核对版本格式、发布提交标题、版本和日志文件的改动、带日期的说明以及 ADR 索引。通过后重新构建和测试，使用 GitHub CLI 发布附件。
- 自动检查无法代替用户授权。即使脚本通过，也要遵守上述审批流程。
