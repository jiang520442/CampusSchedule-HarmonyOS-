# 课程表 · HarmonyOS

一个原生 HarmonyOS（ArkTS / ArkUI）校园课程表应用。周课表、课程管理、作业考试、JSON 导入导出、时间冲突检测，数据全部本地存储。

## 功能

- **周课表**：周次前后切换、回到本周、今天高亮、周末开关；同一格子塞多门课时按周次自动取舍
- **离散周次**：支持 `1-5周,7-18周` 这类不连续上课周次，而非只支持起止周
- **课程管理**：新增 / 编辑 / 删除，8 种配色，自定义星期、节次、周次、单双周
- **时间冲突检测**：保存前按「星期 + 节次区间 + 周次集合」判断是否真的冲突，1 周与 2-3 周的课占同一时段不会被误判
- **作业与考试**：截止时间倒计时、紧急状态标红、勾选完成后自动移入已完成分组
- **学期配置**：开学第一天、第 1 周日期范围、总周数、当前教学周自动推算（开学日非周一时对齐到所在自然周的周一）
- **导入导出**：JSON 备份，支持系统文件选择器选文件与剪贴板两条入口，导入前预览、整表替换走事务

## 技术栈

| 项 | 版本 |
|---|---|
| 语言 / 框架 | ArkTS / ArkUI（声明式） |
| 状态管理 | V1（@State / @Prop / @Link / @StorageLink，不混用 V2） |
| 导航 | Navigation + NavDestination + 自定义路由表，全工程仅一个 @Entry |
| 数据层 | RelationalStore 双表（course / campus_task）+ Preferences |
| 编译 SDK | HarmonyOS 26.0.1 Beta1（API 26） |
| 最低兼容 | compatibleSdkVersion 5.0.0(12) |
| 第三方依赖 | 无 |

## 目录结构

```
CampusSchedule/
├── entry/src/main/ets/
│   ├── entryability/      应用入口
│   ├── pages/             页面（课表、编辑、详情、作业、设置、导入导出）
│   ├── components/        复用组件（步进器、状态视图、卡片）
│   ├── domain/            纯逻辑（周次推算、冲突检测、槽位布局、格式化）
│   ├── repository/        数据访问（Rdb 实现 + 接口）
│   └── common/            常量、容器、日志、备份编解码、提醒服务
├── AppScope/              应用级配置与资源
└── build-profile.json5    构建配置
```

领域层不含任何 `@ohos.*` / `@kit.*` 导入，可独立推理与测试；系统能力全部收敛在 pages 与 repository。

## 构建

需要 DevEco Studio 26.0.1.290（自带 SDK、Node、ohpm、JBR）。

```bat
cd CampusSchedule
build.bat hap        :: 构建未签名 HAP
build.bat clean      :: 清理
build.bat install    :: 构建并安装到已连接设备
```

或直接用 DevEco Studio 打开 `CampusSchedule` 目录运行。

**两条硬约束**：工程路径与 DevEco Studio 安装路径都必须是纯 ASCII，否则 hvigor 报 `00306003`、restool 报 `11210020`。

## 已知限制

- **课前提醒**：已接入 `reminderAgentManager` 后台代理提醒，按当前教学周筛选、上限 30 条、导入前清理残留；但 HarmonyOS 模拟器把该能力配额设为 0（实测已注册 0 条仍报 `1700002`），需真机验证。
- **桌面服务卡片**：未实现。
- 深色模式有配色资源但未逐页实测。

## 文档

- `开发实施说明.md`：需求对照、数据模型、关键实现、验证边界、踩过的坑
- `使用说明.md`：开箱即用指南（三种运行方式、导入课表步骤、常见问题）
- `import-schedule.json`：示例课表数据（27 门课，可直接导入）
- `shots/`：模拟器实测截图

## License

仅用于课程学习与个人使用。
