# 安装、更新与分发

## 目标

为[产品需求](../specs/pinyinpatch.md)补充当前用户安装包、WinGet 收录和面板手动检查更新。保留两份便携包，避免打扰已有登录任务。实现选择见 [ADR-0003](../adrs/0003-distribution.md)。

## 步骤

- [x] 在快速开始、便携包内和排障文档说明下载标记、校验与按文件询问。
- [x] 实现并测试管理面板的手动更新检查。
- [x] 构建简体中文安装包，验证安装、升级、卸载与不同路径的登录任务。
- [x] 从最终安装包生成 WinGet 多文件清单，用 WinGet 校验，接入 CI 和发布流程。
- [x] 复核版本、发布附件和清单，提交 [WinGet 社区收录申请 #518025](https://github.com/microsoft/winget-pkgs/pull/518025)。

## 检查记录

| 检查 | 结果 |
| --- | --- |
| 重复询问 | 本机 Windows 11 下载并解压的 0.1.0 版 Core 保留 ZIP 的互联网来源信息。用户解除锁定前后 SHA-256 一致，附件策略预检从 Prompt 变为 Enable。用户提供的另一款未签名便携软件也出现相同窗口。项目无需更改系统策略。 |
| 环境 | 本机 WinGet 1.30.320。官方 Inno Setup 7.1.1 x64 包的 SHA-256 和发布者签名已复核。 |
| 更新检查 | 0.1.0 基线上 Release 构建零警告。常规测试模拟数字版本比较、异常标签、预发布、草稿、跳转、过大响应和取消。打包后的面板实测显示检查进度，重复点击不可用，成功读取 v0.1.0 并显示“已是最新稳定版”和发布链接。 |
| 登录任务迁移 | 共 100 项托管检查。另用随机名称注册测试任务，12 项实测通过，包括禁止从其他副本直接停用、拒绝过期确认和双向迁移。复制诊断只包含状态提示，不包含两个路径。 |
| 安装与卸载 | 普通账户下静默安装、带进度升级、同版修复、拒绝降级、快捷方式、文件摘要、卸载条目与清理均通过。初测发现卸载器会启动第二阶段进程，已改为等待整个进程树退出。任务 XML 中的主体和触发器可能分别使用 SID 和账户名。修正后，三次卸载分别移除本安装任务、保留其他路径任务、保留其他来源任务。正式便携任务 XML 哈希前后一致。 |
| 分发流程 | 三份 WinGet 1.28.0 清单通过本机 `winget validate`，错误安装包摘要被拒绝。三个工作流均通过 actionlint。个人电脑未更改本地清单策略，使用发布后的一次性 Windows 工作流实测 WinGet。 |
| 正式发布 | [Windows CI](https://github.com/yiming564/PinyinPatch/actions/runs/51949270107) 与[发布工作流](https://github.com/yiming564/PinyinPatch/actions/runs/51949270487) 通过。[0.2.0 的四个附件](https://github.com/yiming564/PinyinPatch/releases/tag/v0.2.0) 已重新下载，逐一核对 GitHub 的 SHA-256 及校验文件，两个 ZIP 中的 Core 一致。 |
| 验收环境 | GitHub 的 Windows Server 2025 镜像预装的旧版应用安装程序缺少 x64 载荷。按授权仅向 main 推送 WinGet 工作流修复，固定微软客户端和依赖的 SHA-256，保留原标签和发布文件。[工作流修复后的 CI](https://github.com/yiming564/PinyinPatch/actions/runs/51951940266) 通过。 |
| 发布后预检 | [WinGet 分步预检](https://github.com/yiming564/PinyinPatch/actions/runs/51951940544) 校验清单、按清单下载、比对正式附件摘要、独立静默安装，并检查两个程序和卸载条目的版本。随后 WinGet 按产品标识卸载，目录和卸载条目都已移除。发布工作流、正式附件重新生成、预检和 PR 中的三份 YAML 逐字节一致。 |
| 直接安装 | [临时机上的清单安装](https://github.com/yiming564/PinyinPatch/actions/runs/51951944704) 正确识别安装程序和静默参数，哈希检查通过，但在安装器启动前超时。仅观察到 WinGet 的 `Window Dialog`，没有可读的对话框正文。测试未自动确认或修改系统安全设置。PR 已注明该限制。 |
| 发布后更新检查 | 发布后匿名接口一度返回 HTTP 403。确认 GitHub 限额耗尽，等待额度恢复后用 `--check-github` 实测同一更新服务，成功返回 [v0.2.0 的发布页](https://github.com/yiming564/PinyinPatch/releases/tag/v0.2.0)。 |
| 微软社区验证 | [WinGet 的 10 项自动检查](https://github.com/microsoft/winget-pkgs/runs/160626995373) 全部通过，包括安装器扫描和[微软环境中的实际安装](https://github.com/microsoft/winget-pkgs/runs/160626990784)。验证报告中的 SHA-256 与正式附件相同。[CLA 检查](https://github.com/microsoft/winget-pkgs/runs/160631848476) 也已通过。 |

## 交接

截至 2026-12-26，[收录 PR](https://github.com/microsoft/winget-pkgs/pull/518025) 已标记 `Validation-Completed`，等待维护者审批。合并后需确认源同步，再按照[版本发布指南](../releases.md#winget)运行社区源安装测试。
