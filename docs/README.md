# 文档地图

项目级规则见[协作约定](../AGENTS.md)。目录或工作流程变化时同步更新本页。

| 位置 | 用途 |
| --- | --- |
| [使用说明](../README.md) | 下载、试用、自启动、更新与移除 |
| [故障排查](troubleshooting.md) | 根据症状和结果码定位问题，安全地提供反馈 |
| [开发指南](development.md) | 准备工具链、构建、测试、打包和实机验证 |
| [产品需求与验收](specs/pinyinpatch.md) | 现象、用户期望、边界与可观察的结果 |
| [实施记录](plans/pinyinpatch.md) | 跟踪进度、实测证据和待检查项目 |
| [安装与分发记录](plans/distribution.md) | 安装选项、版本迁移、更新检查、WinGet 验收和收录状态 |
| [Core 调用约定](core.md) | 命令行、JSON 协议、错误码与安全边界 |
| [架构决策](adrs/README.md) | 记录影响后续维护的技术选择 |
| [版本发布](releases.md) | Git 提交、版本审批和推送规则 |
| [更新日志](../CHANGELOG.md#unreleased) | 面向用户记录变更 |

## 如何维护

1. 动手前阅读相关文档和已有实现。优先更新现有文档，小修改只需更新相关内容。
2. 需求写入[规格](specs/TEMPLATE.md)，重要选择写入 [ADR](adrs/TEMPLATE.md)，多步任务用[计划](plans/TEMPLATE.md)跟踪。创建文件时复制模板，删除提示和空章节，使用简短的英文文件名。ADR 使用[顺序编号](adrs/README.md)。
3. 每到检查点运行相关验证，对照验收标准记录结果、缺口和下一步。使用相对链接，避免在多处维护同一事实。
