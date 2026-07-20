# Codex Micro 买不起，复刻个不要钱的 App 版

> 一个原生 SwiftUI 应用，把启动任务、查看状态、审批变更和触发常用技能，做成直观、可触摸的移动控制面板。

项目地址：[GitHubxsy/agentdeck](https://github.com/GitHubxsy/agentdeck)

![真实 Codex Micro 与 AgentDeck App](images/agentdeck-hero-v2.png)

## 背景：先复刻一个 App 版本

OpenAI 发布了新的硬件控制器 Codex Micro，但价格有点贵。我在淘宝买的自定义键盘还没到，于是决定先复刻一个 App 版本。

这就是 AgentDeck：把 Codex Micro 的核心交互思路搬到 iPhone，用触屏完成任务发起、状态查看、结果确认和常用操作。

![AgentDeck 首页](images/agentdeck-home.png)

## 核心功能

- **一键启动 Codex 任务**：输入需求，选择 Quick、Balanced、Deep 或 Maximum 推理深度。
- **可视化 Agent 状态**：用 `idle`、`thinking`、`complete`、`needs input` 和 `error` 五种状态快速判断进度。
- **触摸式控制**：支持 New、Retry、Accept、Reject、Refactor 等高频动作，并提供触感反馈。
- **快捷技能**：内置 Explain、Test、Document、Refactor 四类操作，并预留六层可编程布局。
- **语音与系统入口**：支持设备端语音输入，以及 App Intents / Shortcuts 快速打开或准备任务。
- **实时执行面板**：在首页查看当前任务、最新消息和需要人工介入的节点。

![Codex 任务输入与推理深度](images/agentdeck-prompt.png)

## 技术架构

AgentDeck 由 iPhone App、Mac Bridge 和 Codex 三部分组成。

![AgentDeck 技术架构](images/agentdeck-architecture.png)

### 原生 SwiftUI

界面完全使用 SwiftUI 构建，采用 `Observation` 管理 Agent、活动记录、推理深度和控制状态。机械按键、旋钮、状态灯等视觉元素也是 SwiftUI 组件，因此可以自然适配不同屏幕并提供动画与触感反馈。

### App Intents

App Intents 把“打开 AgentDeck”和“准备一个编码任务”暴露给快捷指令等系统入口。用户不必先进入 App 再逐层操作，常用流程可以直接被系统唤起。

### Codex Bridge

iPhone 不直接保存 Codex 登录凭证。Mac 上的轻量 Node.js Bridge 复用本地 Codex 登录，通过 `codex app-server --stdio` 创建真实 Thread 和 Turn，再把状态、消息和审批请求转换为经过 Token 鉴权的 HTTP API。

这种结构既保留了原生移动体验，也把代码仓库、命令执行和账号凭证留在开发者的 Mac 上。

![Codex 连接设置](images/agentdeck-settings.png)

> Simulator 可以使用 `127.0.0.1`。真机需要填写 Mac 的局域网地址与高强度 Token；开发用 HTTP Bridge 只应运行在可信局域网，公网连接应增加 TLS、VPN 或 SSH 隧道。

## 一次任务如何执行

![AgentDeck 任务流](images/agentdeck-workflow.png)

用户提交需求后，App 创建本地 Agent 卡片；Bridge 在 Mac 上启动真实 Codex 任务，并持续同步进度。当 Codex 需要权限或人工判断时，Agent 状态会切换为 `needs input`，用户可直接在手机上接受或拒绝。完成后，结果与关键事件会进入 Activity 页面。

## 真机验证

![AgentDeck 在 iPhone 上完成真实 Codex 任务](images/agentdeck-iphone-complete.jpg)

在 iPhone 17 Pro 的实际运行中，任务 `hello` 已通过 Bridge 交给 Codex，并在 AgentDeck 中同步为 `Complete / 100%`。这说明当前版本已经跑通从手机发起、Mac 执行到结果回传的完整链路。

## 当前进展

目前 AgentDeck 已完成：

- iOS 17+ 原生 SwiftUI 界面；
- 真机签名，并安装到 iPhone 17 Pro；
- App Intents、语音输入与触感反馈；
- AgentDeck → Mac Bridge → Codex app-server 的真实链路；
- 局域网 Token 鉴权与连接测试页。

## 最后的体验

实际使用后，App 版的体验并没有想象中好。此类高频控制更需要实体按键带来的触感、盲操作和即时反馈，触屏很难完全替代。

因此，AgentDeck 将暂停后续迭代，等待自定义键盘到手后再继续探索更合适的实体交互方案。
