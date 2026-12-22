---
name: git-conventions
description: Use when committing, naming branches, creating PRs, or checking Git conventions in this project
---

# Git 与 PR 规范

## 提交规则

- 提交前确认已通过对应模块的 `python3 scripts/sdk_verify.py` 验证，并检查 `git status` 与完整 diff，按文件精确暂存（禁用 `git add -A` / `git add .`）。
- 只在用户明确要求时执行 commit、push、PR；严禁擅自合并到 `master` 或打发版 tag。

## Commit Message

格式：`<type>(<scope>): <subject>`

- **type**：`feat`、`fix`、`docs`、`style`、`refactor`、`perf`、`test`、`chore`、`ci`、`revert`
- **subject**：英文祈使句，首字母小写，≤ 50 字符，结尾不加句号
- **scope**：
  - 仅限单产品线时填 `saas` 或 `cdp`（NewSaaS 或跨产品线省略 scope）；
  - 或填子模块 `autotrack`、`circle`、`mobiledebugger`、`giokit`、`hybrid`、`flutter`（不与产品线混用）。
- AI 参与的提交末尾附带真实模型签名：
  `Co-Authored-By: <AgentName> (<ActualModel>) <noreply@anthropic.com>`

## 分支与 PR

- 主分支：`master`；功能分支：`<type>/<short-description>`（基于最新 `origin/master`）；发版分支：`release/v<version>`；热修复：`hotfix/<description>`。
- PR 描述须包含：1. 背景与目标；2. 主要变更与影响范围；3. 实际执行的 `sdk_verify.py` 构建/单测结果；4. 未验证项、既有失败或风险。

## 版本标签注意

只有用户明确要求发版时才升级版本号或打 tag（完整流程走 `release` skill）。历史 tag **不带 `v` 前缀**（GrowingAnalytics 为 `<version>` 如 `2.10.0`，GrowingToolsKit 为 `giokit-<version>`）。
