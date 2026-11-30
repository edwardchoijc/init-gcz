# init-gcz

init git commitlint env — 基于 Conventional Commits 规范的 commit message 校验与发版环境。

包含：

- **commitlint** + **husky** —— 提交时通过 `commit-msg` 钩子校验 commit message 是否符合规范。
- **commitizen** —— 交互式引导书写规范的 commit message（可选，`npm run commit`）。
- **commit-and-tag-version** —— 本地手动发版：自动升版本号、生成 CHANGELOG、打 git tag。

## 一键配置

安装前请准备 Git、npm 和 Node.js 22.12.0 或更高版本。

在需要配置的 git 项目根目录下执行：

```shell
/bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/edwardchoijc/init-gcz/HEAD/install.sh)"
```

脚本会临时 clone 本仓库，把提交配置部署到当前项目，最后自动清理临时目录。普通仓库和 git worktree 均可使用。

- 新增配置文件、依赖目录、lockfile、Husky 生成的钩子和覆盖备份的忽略规则会追加到项目的 `.gitignore`，保留原有内容，不重复添加相同规则。
- 如果已有 `package.json`，脚本会保留它、打印需要合并的 `scripts`、`engines`、`devDependencies` 和 `config.commitizen`，并跳过自动执行 `npm install` 和 `npm run prepare`。合并时保留已有脚本命令和更严格的 Node.js 版本要求。
- 其他配置文件内容不同时，会提示是否备份并覆盖，默认保留。内容相同则跳过。没有交互终端时保留原文件；符号链接也会保留，交由用户手动处理。
- 没有现成的 `package.json` 且配置冲突均已解决时，脚本会自动安装依赖并启用 Husky。否则请按提示完成配置后执行 `npm install` 和 `npm run prepare`。

Git 忽略规则只对未跟踪文件生效。已跟踪的配置文件经确认覆盖后，变更仍会显示在 `git status` 中；手动合并已有 `package.json` 的变更也会正常显示。

## 日常使用

- 正常 `git commit`，不符合 Conventional Commits 规范的 message 会被 `commit-msg` 钩子拦下。
- 也可用 `npm run commit` 交互式书写规范的 commit message。

## 发版

积累若干 `feat:` / `fix:` 等规范提交后，需要发版时执行：

```shell
npm run release
```

它会根据 commit 类型自动升版本号、生成/追加 `CHANGELOG.md` 并打好 git tag，随后推送：

```shell
git push --follow-tags
```
