# SM Plan — SwiftUI 实现规格书

> 这份文档是 SuperMemo Plan 克隆项目的完整实现规格。目标是：读完这份文档后，能一次写出完整、可运行的应用，不需要再做任何设计决策。

---

## 1. 项目概述

### 1.1 目标
克隆 [SuperMemo Plan](https://help.supermemo.org/wiki/Plan) 的核心功能，作为每日时间规划器在 macOS 上原生运行。

### 1.2 运行环境
- **平台**：macOS 14 Sonoma 及以上（MenuBarExtra API 要求）
- **架构**：arm64 + x86_64（universal binary，可选）
- **Swift**：6.0 及以上（Swift 6.2 已验证可用）
- **部署方式**：独立 `.app` bundle，用户可拷贝至 `/Applications/` 或留在 vault 内

### 1.3 非目标
- 不做云同步（用户已有 iCloud Drive 同步 vault）
- 不做多日视图/周报表（MVP 范围之外）
- 不做跨平台（仅 macOS 原生）
- 不做 Obsidian 双向同步（仅单向导出）

---

## 2. 功能需求（来自 SuperMemo Plan wiki 提取）

### 2.1 活动类型
| 类型 | 含义 | 标识 | 行为 |
|------|------|------|------|
| Flexible | 灵活块 | 无标识 | 开始时间和时长都可调 |
| Fixed | 固定时间 | `F` | 开始时间锁定，时长保持原值 |
| Rigid | 固定时长 | `R` | 时长锁定不压缩，开始时间浮动 |
| Fixed+Rigid | 全固定 | `FR` | 开始时间和时长都锁定 |

### 2.2 数据字段（每个活动）
| 字段 | 类型 | 含义 |
|------|------|------|
| Activity | String | 名称 |
| Length | Int (min) | 用户期望的时长 |
| Start | Int (min-from-midnight) | 初始计划开始时间 |
| OptLen | Int | 算法优化后的时长 |
| OptStart | Int | 算法优化后的开始时间 |
| OptShift | Int (派生) | `OptLen - Length`，压缩 = 负，扩展 = 正 |
| ActLen | Int? | 实际时长（执行完后填） |
| ActStart | Date? | 实际开始时间戳 |
| Delay | Int (派生) | `actualStartMins - OptStart`，正 = 迟到 |
| Percent | Double (派生) | `ActLen / OptLen × 100` |

### 2.3 操作（全部需要实现）
1. **Add** — 添加新活动
2. **Delete** — 删除活动
3. **Insert** — 在指定位置插入活动
4. **Split** — 将一个活动拆成两段（用户输入拆分点分钟数）
5. **Merge** — 将相邻两个活动合并成一个
6. **Fix** — 切换 Fixed 标记，需要输入固定开始时间
7. **Rigid** — 切换 Rigid 标记
8. **Weight** — 设置权重（数字，默认 1.0）
9. **Adjust** — 修改期望时长
10. **Move** — 上下调整活动顺序
11. **Rename** — 修改活动名称
12. **Begin** — 开始执行某活动（记录 actualStart）
13. **Terminate** — 结束当前活动（记录 actualEnd）
14. **Skip** — 手动跳过某活动（标记 skipped）
15. **Recalc** — 手动触发重新计算（自动执行后仍保留）

### 2.4 执行流程
1. 早晨创建或继承昨日模板
2. 按需调整活动顺序、类型、权重
3. 到点按 `Begin` 开始活动；算法立即基于当前时间重排后续
4. 活动结束按 `Terminate`；超时/提前的差值被后续灵活块吸收
5. 错过活动可 `Skip`，其时长回收给后续块
6. 一天结束时 `Export` 到 Obsidian Daily 笔记

### 2.5 延迟分析（每日汇总）
| 指标 | 定义 |
|------|------|
| Delayed | `Σ max(0, actualStartMins - optStart)` 对所有 done 活动 |
| Extras | `Σ max(0, actualDuration - optLen)` 对所有 done 活动 |
| Lost | `Σ length` 对所有 skipped 活动 |

### 2.6 本实现新增特性
| 特性 | 说明 | 来源 |
|------|------|------|
| 权重系统 | `weight: Double`，默认 1.0，越大越不容易被砍 | 用户 `daily-plan.md` 模板 |
| 最小时长阈值 | 压缩到 < 15min 的活动整体跳过 | 用户 `daily-plan.md` 模板 |
| 级联跳过 | 跳过后释放的时长循环再分配 | 本实现扩展 |
| 原生通知 + 声音 | `UserNotifications` + `Ping.aiff` | 本实现扩展 |
| 全局热键 | 后台响应 ⌘⌥B / ⌘⌥T / ⌘⌥Space | 本实现扩展 |
| 菜单栏常驻 | 始终显示当前活动 + 倒计时 | 本实现扩展 |

---

## 3. 架构

### 3.1 技术栈
| 层 | 选型 | 理由 |
|----|------|------|
| 语言 | Swift 6.0+ | 系统自带 |
| UI | SwiftUI | `MenuBarExtra`、`Table`、`@Observable` 都原生 |
| 构建 | Swift Package Manager | 不依赖 Xcode |
| 持久化 | JSON + Codable | 每天一个文件，人类可读 |
| 通知 | `UserNotifications` framework | 原生，带声音 |
| 全局热键 | [HotKey 0.2.1](https://github.com/soffes/HotKey) (SPM) | 封装 Carbon API，简单可靠 |
| 并发模型 | `@MainActor` 孤立 UI + `Sendable` 值类型 | Swift 6 严格并发下的标准做法 |

### 3.2 目录结构

```
.config/tools/sm-plan/
├── Package.swift                    # SPM 清单
├── Info.plist                       # App bundle metadata
├── build.sh                         # 编译 + 打包 .app 的脚本
├── SPEC.md                          # 本文档
├── Sources/SMPlan/
│   ├── SMPlanApp.swift              # @main App struct
│   ├── AppState.swift               # 应用全局状态 (@Observable)
│   ├── Models/
│   │   ├── Activity.swift
│   │   ├── DayPlan.swift
│   │   └── Enums.swift              # ActivityType、ActivityStatus
│   ├── Algorithm/
│   │   ├── Scheduler.swift          # 调度算法主入口
│   │   └── Segment.swift            # 段内分配逻辑
│   ├── ViewModels/
│   │   └── PlanViewModel.swift      # 连接 UI 与算法/存储的中介
│   ├── Views/
│   │   ├── MainWindow.swift         # 主窗口容器 (WindowGroup 内容)
│   │   ├── TimelineTable.swift      # 活动表格
│   │   ├── ActivityRow.swift        # 单行渲染
│   │   ├── EditActivitySheet.swift  # 添加/编辑弹窗
│   │   ├── StatusBar.swift          # 底部状态栏
│   │   ├── DayHeader.swift          # 顶部日期/时间栏
│   │   └── MenuBarContent.swift     # 菜单栏下拉内容
│   ├── Services/
│   │   ├── JSONStorage.swift        # data/YYYY-MM-DD.json 读写
│   │   ├── MarkdownExporter.swift   # 导出到 Daily/YYYY-MM-DD.md
│   │   ├── NotificationService.swift # UserNotifications 封装
│   │   └── HotKeyService.swift      # 全局热键注册
│   └── Utilities/
│       ├── TimeUtils.swift          # HH:MM ↔ minutes ↔ Date 转换
│       └── AppPaths.swift           # vault、data、Daily 路径解析
├── Tests/SMPlanTests/
│   ├── SchedulerTests.swift         # 调度算法测试（必须通过）
│   ├── JSONStorageTests.swift       # 持久化测试
│   └── MarkdownExporterTests.swift  # 导出格式测试
├── data/                            # JSON 每日数据（运行时创建）
│   └── .gitkeep
└── build/                           # SMPlan.app 产物目录（gitignore）
```

### 3.3 模块职责一览
| 模块 | 职责 | 依赖 |
|------|------|------|
| `Models/*` | 纯数据类型，Codable、Hashable、Sendable | Foundation |
| `Algorithm/*` | 纯函数式调度算法，无副作用 | Models |
| `Services/*` | I/O：文件读写、通知调度、热键注册 | Models, Foundation |
| `ViewModels/*` | `@Observable` 类，状态中心 + 业务逻辑编排 | Algorithm, Services |
| `Views/*` | SwiftUI 视图，无业务逻辑 | ViewModels |
| `SMPlanApp.swift` | `@main`，装配所有依赖 | 全部 |

---

## 4. 数据模型

### 4.1 `ActivityType`（enum, String-raw）
| 成员 | rawValue | 含义 |
|------|----------|------|
| `.flexible` | `"flex"` | 灵活块 |
| `.fixed` | `"F"` | 固定时间 |
| `.rigid` | `"R"` | 固定时长 |
| `.fixedRigid` | `"FR"` | 全固定 |

派生属性：
- `displayLabel: String` — 返回 `"", "F", "R", "F+R"`，用于 UI
- `hasFixedStart: Bool` — `.fixed` 或 `.fixedRigid` 时为 true
- `hasFixedDuration: Bool` — `.rigid` 或 `.fixedRigid` 时为 true

Codable、Sendable、CaseIterable、Hashable 必须实现。

### 4.2 `ActivityStatus`（enum, String-raw）
| 成员 | rawValue | 含义 |
|------|----------|------|
| `.pending` | `"pending"` | 未开始 |
| `.active` | `"active"` | 正在执行（按过 Begin，未 Terminate） |
| `.done` | `"done"` | 已完成 |
| `.skipped` | `"skipped"` | 已跳过（压缩到 < 15min 或手动 Skip） |

Codable、Sendable、Hashable。

### 4.3 `Activity`（struct, Identifiable + Codable + Hashable + Sendable）

| 字段 | 类型 | 默认值 | 说明 |
|------|------|--------|------|
| `id` | `UUID` | `UUID()` | 稳定标识，跨编辑不变 |
| `name` | `String` | — | 显示名 |
| `length` | `Int` | — | 用户输入的期望时长（分钟） |
| `type` | `ActivityType` | `.flexible` | |
| `weight` | `Double` | `1.0` | 最小值 0.1，压缩时权重越大越少砍 |
| `fixedStart` | `Int?` | `nil` | Fixed/FR 类型的固定开始（分钟数） |
| `optLen` | `Int` | = `length` | 调度器计算的优化时长 |
| `optStart` | `Int` | `0` | 调度器计算的优化开始（分钟数） |
| `actualStart` | `Date?` | `nil` | Begin 时记录 |
| `actualEnd` | `Date?` | `nil` | Terminate 时记录 |
| `status` | `ActivityStatus` | `.pending` | |

派生属性（只读）：
- `optShift: Int` — `optLen - length`
- `optEnd: Int` — `optStart + optLen`
- `actualDuration: Int?` — `end - start` 分钟数，需要两者都存在
- `percent: Double?` — `actualDuration / optLen × 100`
- `delay(on date: String) -> Int?` — 需要 date 解析 `actualStart`
- `overtime: Int?` — `actualDuration - optLen`

**不变式**：
- `weight >= 0.1`
- `length >= 0`（0 合法，视为占位符）
- 若 `type.hasFixedStart`，则 `fixedStart != nil`
- 若 `type == .rigid`，则 `optLen == length`（调度器保证）

### 4.4 `DayPlan`（struct, Identifiable + Codable + Hashable + Sendable）

| 字段 | 类型 | 说明 |
|------|------|------|
| `date` | `String` | `"YYYY-MM-DD"`，同时作为 `id` |
| `dayStart` | `Int` | 起始分钟数（`HH*60+MM`） |
| `dayEnd` | `Int` | 结束分钟数，可 > 1440（跨午夜） |
| `activities` | `[Activity]` | 按出现顺序排列（非按时间排序） |
| `createdAt` | `Date` | 创建时间戳 |
| `modifiedAt` | `Date` | 每次 save 时更新 |

派生属性：
- `availableMinutes: Int` — `dayEnd - dayStart`
- `totalPlannedMinutes: Int` — `Σ activity.length`
- `totalOptimalMinutes: Int` — `Σ activity.optLen`
- `totalOverrun: Int` — `max(0, totalPlanned - available)`
- `activeIndex: Int?` — 第一个 `status == .active` 的索引
- `summary: Summary` — 延迟分析结果（见 §4.5）

### 4.5 `DayPlan.Summary`（嵌套 struct, Equatable + Sendable）
| 字段 | 类型 | 说明 |
|------|------|------|
| `delayed` | `Int` | 迟到总分钟 |
| `extras` | `Int` | 超时总分钟 |
| `lost` | `Int` | 跳过损失总分钟 |

---

## 5. JSON 存储格式

### 5.1 文件位置
- **开发模式**：`.config/tools/sm-plan/data/YYYY-MM-DD.json`（基于 `SMPLAN_DATA_DIR` 环境变量）
- **安装模式**：`~/Library/Application Support/SMPlan/data/YYYY-MM-DD.json`
- 默认行为：读 `SMPLAN_DATA_DIR` 环境变量，未设则用 Application Support

### 5.2 JSON Schema（完整示例）
```json
{
  "date": "2026-04-16",
  "dayStart": 630,
  "dayEnd": 1440,
  "activities": [
    {
      "id": "E7B9A1C3-4D5F-6789-ABCD-EF0123456789",
      "name": "TOEFL 精听",
      "length": 90,
      "type": "R",
      "weight": 3.0,
      "fixedStart": null,
      "optLen": 90,
      "optStart": 630,
      "actualStart": "2026-04-16T10:35:12Z",
      "actualEnd": "2026-04-16T12:10:05Z",
      "status": "done"
    },
    {
      "id": "...",
      "name": "午饭",
      "length": 60,
      "type": "F",
      "weight": 1.0,
      "fixedStart": 720,
      "optLen": 60,
      "optStart": 720,
      "actualStart": null,
      "actualEnd": null,
      "status": "pending"
    }
  ],
  "createdAt": "2026-04-16T01:00:00Z",
  "modifiedAt": "2026-04-16T03:15:42Z"
}
```

### 5.3 编码约定
- `JSONEncoder.outputFormatting = [.prettyPrinted, .sortedKeys]`
- `JSONEncoder.dateEncodingStrategy = .iso8601`
- `JSONDecoder.dateDecodingStrategy = .iso8601`
- UUID 用标准大写带连字符格式

### 5.4 原子写入协议
写入步骤，全部在 `JSONStorage.save(_:)` 内：
1. 确保 `data/` 目录存在（必要时 `createDirectory`）
2. 编码为 Data
3. 写入 `YYYY-MM-DD.json.tmp`
4. 用 `FileManager.replaceItemAt` 或 `moveItem` 重命名为 `YYYY-MM-DD.json`
5. 任何一步失败都抛 Error，不要吞掉

**不要**使用 `data.write(to:)` 直接写目标文件（写到一半崩溃会损坏文件）。

---

## 6. 调度算法

### 6.1 算法概览（三阶段）
```
Phase A: 锁定阶段
  - 遍历活动，对 done/active 状态的活动锁定 optStart/optLen
  - 维护 cursor（下一个未锁定活动的起始时间）

Phase B: 分段阶段
  - 从 cursor 到 dayEnd 的剩余时间线内
  - 用 Fixed/FixedRigid 活动作为锚点，把时间线切成多个 segment
  - Fixed 活动自身的 optStart/optLen 在此阶段确定

Phase C: 分配阶段
  - 对每个 segment 独立运行段内分配
  - Rigid 活动保持 length 不变
  - Flex 活动根据总需 vs 总剩计算压缩/扩展
  - 压缩时用权重反比公式，触发 < 15min 级联跳过
```

### 6.2 Phase A — 锁定阶段（伪代码）
```
cursor = plan.dayStart
remainingStart = 0

for i in 0..<plan.activities.count:
    act = plan.activities[i]
    match act.status:
        case .done:
            # 用实际时间覆盖 opt 字段
            if actualStart != nil && actualDuration != nil:
                act.optStart = minutes(actualStart)
                act.optLen = actualDuration
            else:
                act.optStart = cursor
                # optLen 保留
            cursor = act.optStart + act.optLen
            remainingStart = i + 1

        case .active:
            # 正在运行，optStart 锁定在 actualStart
            if actualStart != nil:
                act.optStart = minutes(actualStart)
                act.optLen = keepOrDefault  # 见 6.2.1
                cursor = act.optStart + act.optLen
            remainingStart = i + 1   # active 本身也视作已锁定
            break  # 后面的活动进入 Phase B

        case .pending | .skipped:
            break  # 进入 Phase B
```

#### 6.2.1 Active 活动的 optLen 处理
- 若 `optLen > 0`，保留之前调度得到的值
- 否则使用 `length`
- Active 活动不参与后续 segment 分配

### 6.3 Phase B — 分段阶段（伪代码）
```
segments = []                # [(start, end, indices)]
currentIndices = []
segStart = cursor

for i in remainingStart..<plan.activities.count:
    act = plan.activities[i]
    if act.type.hasFixedStart && act.fixedStart != nil:
        fs = act.fixedStart
        # 关闭当前 segment
        if !currentIndices.isEmpty:
            segments.append((segStart, fs, currentIndices))
            currentIndices = []
        # Fixed 活动自身固定
        act.optStart = fs
        act.optLen = act.length
        if act.status == .skipped: act.status = .pending
        segStart = fs + act.length
    else:
        currentIndices.append(i)

# 末尾段
if !currentIndices.isEmpty:
    segments.append((segStart, plan.dayEnd, currentIndices))
```

**边界情况**：
- 若 Fixed 活动的 `fixedStart < cursor`，段长度为负，视为不可满足（见 §6.8）
- 若两个连续 Fixed 活动重叠（前者的 end > 后者的 fixedStart），保留前者，后者的 segStart 仍按公式，可能导致后者段长度为负

### 6.4 Phase C — 段内分配（伪代码）
```
function distributeSegment(segment):
    available = segment.end - segment.start
    if available <= 0:
        for i in segment.indices:
            act[i].optLen = 0
            act[i].optStart = segment.start
            if act[i].status == .pending: act[i].status = .skipped
        return

    rigidIndices = [i for i in segment.indices if act[i].type == .rigid]
    flexIndices = [i for i in segment.indices if act[i].type != .rigid]
    rigidTotal = Σ act[i].length for i in rigidIndices
    flexDesired = Σ act[i].length for i in flexIndices
    availableForFlex = available - rigidTotal

    # 先设 rigid
    for i in rigidIndices:
        act[i].optLen = act[i].length
        if act[i].status == .skipped: act[i].status = .pending

    # 设 flex
    if flexIndices.isEmpty: pass  # 只有 rigid
    elif availableForFlex <= 0:   # 全被 rigid 占满
        for i in flexIndices:
            act[i].optLen = 0
            if act[i].status == .pending: act[i].status = .skipped
    else:
        excess = flexDesired - availableForFlex
        if excess > 0:
            compressFlex(flexIndices, excess)
        elif excess < 0:
            expandFlex(flexIndices, availableForFlex, flexDesired)
        else:
            for i in flexIndices:
                act[i].optLen = act[i].length
                if act[i].status == .skipped: act[i].status = .pending

        # 修正舍入误差，把 diff 加到最大 flex 块上
        total = Σ act[i].optLen for i in segment.indices
        diff = available - total
        if diff != 0:
            largest = argmax(flexIndices by optLen, filter optLen > 0)
            if largest != nil:
                act[largest].optLen = max(0, act[largest].optLen + diff)

    # 按顺序分配 optStart
    c = segment.start
    for i in segment.indices:
        act[i].optStart = c
        c += act[i].optLen
```

### 6.5 压缩算法：`compressFlex(indices, excess)` — 权重反比 + 级联跳过

核心公式：
```
compressibility_i = length_i / weight_i
total_c = Σ compressibility_i (over active indices)
share_i = compressibility_i / total_c
cut_i = round(share_i × remainingExcess)
newLen_i = length_i - cut_i
```

级联跳过算法（伪代码）：
```
function compressFlex(indices, excess):
    remainingExcess = excess
    skipSet = {}

    for pass in 0..<indices.count:
        active = [i for i in indices if i not in skipSet]
        if active.isEmpty: break
        total_c = Σ (length_i / weight_i) for i in active
        if total_c == 0: break

        cascaded = false
        for i in active:
            share = (length_i / weight_i) / total_c
            cut = round(share × remainingExcess)
            newLen = length_i - cut
            if newLen < 15:
                act[i].optLen = 0
                if act[i].status in {.pending, .skipped}:
                    act[i].status = .skipped
                skipSet.insert(i)
                remainingExcess -= length_i   # 回收完整长度
                cascaded = true
                break   # 重启 outer 循环
            else:
                act[i].optLen = newLen
                if act[i].status == .skipped: act[i].status = .pending

        if !cascaded: break

    # 级联后可能过度回收，剩余 flex 要扩展
    if remainingExcess < 0:
        survivors = [i for i in indices if i not in skipSet]
        if survivors.isEmpty: return
        totalDesired = Σ length_i for survivors
        if totalDesired == 0: return
        surplus = -remainingExcess
        newTotal = totalDesired + surplus
        ratio = newTotal / totalDesired
        for i in survivors:
            act[i].optLen = round(length_i × ratio)
```

### 6.6 扩展算法：`expandFlex(indices, availableForFlex, flexDesired)`
```
ratio = availableForFlex / flexDesired
for i in indices:
    act[i].optLen = round(length_i × ratio)
    if act[i].status == .skipped: act[i].status = .pending
```

### 6.7 完整工作示例

**输入**：
- 日程 10:00 → 16:00（360 min）
- 活动（按顺序）：
  - A: Flex, 120 min, weight 1
  - B: Rigid, 90 min
  - C: Flex, 120 min, weight 3
  - D: Fixed @12:00, 60 min
  - E: Flex, 120 min, weight 2

**Phase A**：全 pending → cursor = 600, remainingStart = 0

**Phase B** 分段：
- 扫描到 D（Fixed @720）→ 关闭段 1: `(600, 720, [A, B, C])`
- D.optStart = 720, D.optLen = 60, segStart = 780
- 扫描到 E（非 Fixed）→ 加入当前段
- 末尾段 2: `(780, 960, [E])`

**Phase C 段 1 分配**：
- available = 120
- rigidTotal = 90 (B), flexDesired = 240 (A+C), availableForFlex = 30
- excess = 240 - 30 = 210 → 压缩
- Pass 1:
  - total_c = 120/1 + 120/3 = 120 + 40 = 160
  - A cut = round(120/160 × 210) = 158 → newLen = -38 < 15 → 跳过 A
  - remainingExcess = 210 - 120 = 90
- Pass 2: active = [C]
  - total_c = 40
  - C cut = round(40/40 × 90) = 90 → newLen = 30 ≥ 15 → C.optLen = 30
- 舍入校验：A(0) + B(90) + C(30) = 120 = available ✓

**Phase C 段 2 分配**：
- available = 180, flexDesired = 120 (E) → availableForFlex = 180
- excess = -60 → 扩展
- E.optLen = round(120 × 180/120) = 180

**最终 opt 值**：
| # | 名称 | type | len | optLen | optStart | status |
|---|------|------|-----|--------|----------|--------|
| A | — | flex | 120 | 0 | 10:00 | skipped |
| B | — | R | 90 | 90 | 10:00 | pending |
| C | — | flex | 120 | 30 | 11:30 | pending |
| D | — | F | 60 | 60 | 12:00 | pending |
| E | — | flex | 120 | 180 | 13:00 | pending |

### 6.8 边界情况（所有必须处理）
1. **活动列表为空** → 直接 return
2. **dayEnd ≤ dayStart** → 所有 pending 活动变 skipped
3. **Fixed 活动的 fixedStart ≤ cursor** → 段 available ≤ 0，该段所有活动变 skipped，但 Fixed 自身仍保留
4. **两个相邻 Fixed 重叠** → 后者的 segStart 仍按公式，可能段 available 为负
5. **所有 flex 均被级联跳过** → 段内只有 rigid，其总长可能 > available（用户过度规划）；保留 rigid 原长，用户通过 UI 看到溢出
6. **Rigid 超长**：`rigidTotal > available` → rigid 保留原长，flex 全 0，段会溢出；UI 需要显示警告
7. **Active 活动还没 Begin 就 Recalc** → `actualStart == nil`，按 pending 处理

### 6.9 可观测不变式（调度器执行后必然成立）
- 对每个 segment，`Σ optLen == available`（除非过度规划情形 5/6）
- 每个 Rigid 活动，`optLen == length`
- 每个 Fixed 活动，`optStart == fixedStart` 且 `optLen == length`
- 每个 pending 活动，`optLen >= 15 || status == .skipped`
- 活动顺序在执行后不变（算法只改 opt 字段）

---

## 7. UI 规格

### 7.1 主窗口布局（SwiftUI）

```
┌─────────────────────────────────────────────────────────────┐
│  DayHeader                                                   │
│  SM Plan │ 2026-04-16 (Thu) │ 10:30→24:00 │ ⏱ 14:25 │ [<][>]│
├─────────────────────────────────────────────────────────────┤
│                                                              │
│  TimelineTable                                               │
│  #  Flags  Activity              Len  OptLen  Start   Status │
│  ─────────────────────────────────────────────────────────── │
│  1  R w:3  TOEFL 精听             90  90      10:30   ✓done  │
│  2         论文阅读               60  45      12:00   ▶ now  │
│  3  F      午饭                   60  60      12:45   ○      │
│  4     w:3 写代码                120 120      13:45   ○      │
│  5         Survey papers         90  70      15:45   ○      │
│  ...                                                         │
│                                                              │
├─────────────────────────────────────────────────────────────┤
│  StatusBar                                                   │
│  ⏱ Delay: 15m │ Extras: 8m │ Lost: 0m │ Remaining: 6h 30m   │
│  [A]dd [D]el [B]egin [T]erm [F]ix [R]igid [S]plit [E]xport  │
└─────────────────────────────────────────────────────────────┘
```

**窗口尺寸**：
- 初始：900 × 600（由 `.defaultSize`）
- 最小：700 × 400（由 `.windowResizability(.contentMinSize)`）

### 7.2 时间线表格（`TimelineTable`）

SwiftUI `Table` 实现，列定义：
| 列 | 宽度 | 对齐 | 内容 |
|----|------|------|------|
| # | 32 | right | 索引（1-based） |
| Flags | 72 | center | F / R / w:N 组合标签 |
| Activity | flexible, min 200 | leading | 名称，截断加 `…` |
| Len | 60 | right | `length`（灰色） |
| OptLen | 60 | right | `optLen`（若 ≠ len 用黄色，压缩则带 ▼，扩展带 ▲） |
| Start | 72 | center | `optStart` 格式化 `HH:MM` |
| Status | 80 | center | `○ / ▶ / ✓ / ⊘` |

**行视觉状态**：
| status | 视觉 |
|--------|------|
| `.pending` | 默认色 |
| `.active` | 背景高亮（`Color.accentColor.opacity(0.15)`）+ 前缀 `▸` + 闪烁过渡 |
| `.done` | 文字 secondary 色 + 删除线 |
| `.skipped` | 文字 tertiary 色 + 斜体 + 删除线 |

### 7.3 状态栏（`StatusBar`）

两行：
- **行 1**（统计）：`⏱ Delay: {delayed}m │ Extras: {extras}m │ Lost: {lost}m │ Remaining: {Xh Ym}`
- **行 2**（操作提示）：一行列出所有快捷键的括号风格标注 `[A]dd [D]el ...`

当总时长溢出 `availableMinutes` 时：
- 行 1 末尾加红色警告 `⚠ Over by {diff}m`
- 时间线表格底部出现红色分隔线

### 7.4 编辑弹窗（`EditActivitySheet`）

Modal sheet，尺寸 400 × 360。字段：

| 字段 | 控件 | 默认值 | 验证 |
|------|------|--------|------|
| Name | `TextField` | 空 | 非空，去两端空白后 ≥ 1 字符 |
| Length | `TextField` + min button | 0 | 整数，> 0 |
| Type | 4 选 1 `Picker`（segmented） | `.flexible` | — |
| Fixed Start | `DatePicker`（仅 F/FR 启用） | 当前时间 | HH:MM |
| Weight | `Stepper` 或 `TextField` | 1.0 | ≥ 0.1 |

按钮：`Cancel`（Esc）、`Save`（⌘S 或 Enter）
Add vs Edit：标题切换 `"Add Activity"` / `"Edit Activity"`

### 7.5 键盘快捷键（全局在主窗口内）

| 键 | 操作 | 条件 |
|----|------|------|
| `a` | Add | 任何时候 |
| `d` | Delete selected | 有选中 |
| `Enter` | Edit selected | 有选中 |
| `b` | Begin selected | status == .pending |
| `t` | Terminate selected | status == .active |
| `f` | 循环切换 Fixed：无→F→FR→无 | 有选中 |
| `r` | 循环切换 Rigid：无→R→FR→无 | 有选中 |
| `w` | Set weight (inline prompt) | 有选中 |
| `s` | Split（弹 prompt 要分钟数） | 有选中 |
| `m` | Merge with next | 有选中且下一行存在 |
| `x` | Skip manually | status == .pending |
| `e` | Export to Obsidian | 任何时候 |
| `⌘,` | Preferences | 任何时候 |
| `↑/k` `↓/j` | 导航 | 任何时候 |
| `⌘Z` / `⌘⇧Z` | Undo / Redo | 有历史 |
| `q` / `⌘W` | 关闭窗口（不退出） | 任何时候 |
| `⌘Q` | 完全退出 | 任何时候 |
| `[` `]` | 前/后一天 | 任何时候 |
| `0` | 回到今天 | 任何时候 |

### 7.6 鼠标交互
- **单击行** — 选中
- **双击行** — 打开编辑弹窗
- **右键** — 弹出上下文菜单（含所有操作）
- **鼠标滚轮** — 滚动时间线

### 7.7 颜色与字体规范
- 遵循系统 Dark/Light mode
- 强调色用系统 `.accentColor`
- 等宽字体：仅时间列用 `SF Mono` 或 `.monospacedDigit()`
- 名称列用系统默认字体，权重 Regular
- 警告色：系统 `.red`
- 提示色：系统 `.yellow`
- 成功色：系统 `.green`

---

## 8. 菜单栏规格

### 8.1 `MenuBarExtra` 显示内容

**未开始任何活动时**：
```
📋 SM Plan — idle
```
（图标用 SF Symbol `calendar.badge.clock`）

**当前有 active 活动时**：
```
▶ TOEFL 精听 │ 45:23
```
（图标左侧 `play.fill`，文本每秒刷新倒计时）

**所有活动都 done 或 skipped 时**：
```
✓ Day complete
```

**行为**：
- 菜单栏文本的最大宽度约 200 pt（过长用 `…` 截断）
- 当活动超时 > 5min 时，文字变红
- 每秒用 `Timer.publish(every: 1, on: .main, in: .common)` 刷新

### 8.2 下拉菜单内容（点击后展开）
```
┌──────────────────────────────────┐
│ Current: TOEFL 精听 (45:23 left)  │
│ Next:    论文阅读 (60 min)         │
│ ─────────────────────────────────│
│ ▶ Begin Next Activity      ⌘⌥B   │
│ ✓ Complete Current         ⌘⌥T   │
│ ⊘ Skip Current                   │
│ ─────────────────────────────────│
│ ⌘ Open Main Window         ⌘⌥Sp. │
│ 📝 Edit Today's Plan             │
│ 📤 Export to Obsidian      e     │
│ ─────────────────────────────────│
│ Delay: 15m │ Lost: 0m            │
│ ─────────────────────────────────│
│ Preferences...             ⌘,    │
│ Quit SM Plan               ⌘Q    │
└──────────────────────────────────┘
```

下拉由 SwiftUI `Menu`/`MenuBarExtra` 内容构成。

### 8.3 实时刷新机制
- `AppState.clock` 是 `@Observable` 的 `Date` 属性
- `Timer.publish(every: 1)` 更新 `AppState.clock`
- `MenuBarContent` 依赖 `clock`，自动刷新倒计时

---

## 9. 通知规格

### 9.1 权限申请
启动时调用 `UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])`。权限被拒时：
- UI 上在偏好面板显示"通知已禁用，请在系统设置中开启"
- 不阻塞其他功能

### 9.2 触发时机与内容

| 事件 | 触发条件 | 标题 | 正文 | 声音 |
|------|---------|------|------|------|
| 活动即将结束 | 当前 active 剩余 5 min | `⏰ {name} 即将结束` | `还剩 5 分钟，准备切换到 {next.name}` | `.default` |
| Fixed 活动开始前 | 距固定时间 2 min | `🎯 {name} 即将开始` | `{fixedStart} 开始` | `Ping.aiff` |
| 活动已超时 | 实际时长超出 optLen 10 min | `⚠ {name} 已超时` | `计划 {optLen}min，已用 {actualDuration}min` | `.default` |
| 延迟 > 15 min | Begin 时 delay > 15 | `⚠ 迟到 {delay} 分钟` | `算法已自动压缩后续活动` | `.default` |
| 日程完成 | 全部活动 done/skipped | `✓ 今日完成` | 延迟 {delayed}m · 损失 {lost}m | `.default` |

### 9.3 调度策略
- 使用 `UNTimeIntervalNotificationTrigger` 或 `UNCalendarNotificationTrigger`
- 每次 recalculate 后，先 `removePendingNotificationRequests`，再重新调度
- 通知 identifier 规约：`"smplan.{activityId}.{event}"`，方便去重

### 9.4 可交互动作（附加功能）
每个通知可附加两个 action button：
- `UNNotificationAction(identifier: "begin", title: "Begin")`
- `UNNotificationAction(identifier: "skip", title: "Skip")`

用户点击后由 `UNUserNotificationCenterDelegate.didReceive` 路由到 `PlanViewModel` 对应方法。

---

## 10. 全局热键规格

### 10.1 默认绑定
| 热键 | 动作 |
|------|------|
| `⌘⌥B` | Begin 当前 pending 的下一个活动 |
| `⌘⌥T` | Terminate 当前 active 活动 |
| `⌘⌥Space` | 唤出主窗口（带动画 + 居中） |
| `⌘⌥S` | 打开编辑今日计划（选中第一个 pending 活动并编辑） |

### 10.2 HotKey 库集成
```
import HotKey

class HotKeyService {
    private var hotKeys: [HotKey] = []

    func register(viewModel: PlanViewModel) {
        hotKeys = [
            HotKey(key: .b, modifiers: [.command, .option]) { viewModel.beginNext() },
            HotKey(key: .t, modifiers: [.command, .option]) { viewModel.terminateCurrent() },
            HotKey(key: .space, modifiers: [.command, .option]) { openMainWindow() },
            HotKey(key: .s, modifiers: [.command, .option]) { viewModel.editTodayPlan() },
        ]
    }
}
```

### 10.3 冲突与关闭
- 无应用级冲突检测（若用户有其他 app 占用相同组合，系统会让后注册方失败；`HotKey` 不会抛错）
- 偏好面板可关闭单独热键（`@AppStorage` 存布尔）
- App 退出时 hotkeys 数组释放，自动注销

---

## 11. Obsidian 导出规格

### 11.1 文件位置
`{vaultPath}/Daily/YYYY-MM-DD.md`

`vaultPath` 解析优先级：
1. `SMPLAN_VAULT_PATH` 环境变量
2. 偏好设置里的用户输入路径
3. 默认：`~/NoSyncDoc/All in one`（可改）

### 11.2 完整导出模板

```markdown
# 2026-04-16

Start: 10:30 | End: 24:00

## Plan

<!-- sm-plan-start -->
```
10:30  [R/w:3] TOEFL 精听 (90min)
12:00  论文阅读 (45min)
12:45  [F] 午饭 (60min)
13:45  [w:3] 写代码 (120min)
15:45  Survey papers (90min)
```
<!-- sm-plan-end -->

## Actual

<!-- sm-actual-start -->
- 10:35 → 12:10  TOEFL 精听 (95min, +5)
- 12:15 → 12:45  论文阅读 (30min, -15)
<!-- sm-actual-end -->

## End of Day

<!-- sm-summary-start -->
- Delay: 15min
- Extras: 5min
- Lost: 0min
<!-- sm-summary-end -->

<!-- user reflection below, SM Plan won't touch this -->
{{ user's personal reflection, preserved verbatim }}
```

### 11.3 导出规则
1. 若文件不存在：按模板创建完整结构
2. 若文件存在：
   - 查找 `<!-- sm-plan-start -->` 和 `<!-- sm-plan-end -->`，替换中间
   - 同理替换 `sm-actual` 和 `sm-summary` 区块
   - 保留其他所有内容
3. 若存在但缺少 marker：在末尾追加 `## Plan / Actual / Summary` 三个 section（带 markers）

### 11.4 Plan 区块格式细节
每行：`HH:MM  [flags] 名称 (OptLen min)`
- flags 规则：
  - Fixed：`[F]`
  - Rigid：`[R]`
  - Fixed+Rigid：`[FR]`
  - Flex：无 flags 段
  - Weight > 1：`[w:N]` 追加到 flags 里；若已有类型，用 `/` 分隔，如 `[R/w:3]`
  - Flex + weight：单独 `[w:3]`
- 跳过活动行前加 `#` 并列"(skipped)"：`10:00  # TOEFL 精听 (skipped)`

### 11.5 Actual 区块格式
每行：`HH:MM → HH:MM  名称 (ActLen min, ±diff)`
- diff = `actualDuration - optLen`
- 若 actualStart 但没有 actualEnd（活动还在进行）：`HH:MM → ...  名称 (进行中)`

### 11.6 触发方式
- 主窗口 `e` 键
- 菜单栏下拉 `📤 Export to Obsidian`
- 自动触发：每次 recalculate 后可选（偏好里开关）
- 命令行：`SMPlan --export YYYY-MM-DD`（可选，Phase 6 之后）

---

## 12. 构建和打包

### 12.1 `Package.swift` 规格
```
swift-tools-version: 6.0
name: "SMPlan"
platforms: [.macOS(.v14)]
products:
  - .executable("SMPlan", targets: ["SMPlan"])
dependencies:
  - soffes/HotKey (from: "0.2.0")
targets:
  - executableTarget "SMPlan", deps: ["HotKey"], path: "Sources/SMPlan"
  - testTarget "SMPlanTests", deps: ["SMPlan"], path: "Tests/SMPlanTests"
```

### 12.2 `Info.plist` 关键字段
| 键 | 值 | 说明 |
|----|---|------|
| `CFBundleIdentifier` | `com.user.smplan` | Bundle ID |
| `CFBundleName` | `SMPlan` | 显示名 |
| `CFBundleShortVersionString` | `1.0.0` | 版本 |
| `CFBundleVersion` | `1` | 构建号 |
| `LSMinimumSystemVersion` | `14.0` | macOS 14+ |
| `LSUIElement` | `<true/>` | **关键**：无 Dock 图标，仅菜单栏 |
| `NSHumanReadableCopyright` | `© 2026 oioihhh` | — |
| `CFBundleExecutable` | `SMPlan` | 二进制名 |
| `CFBundleIconFile` | `AppIcon` | 图标（可后加） |

### 12.3 `build.sh` 脚本逻辑
```
#!/bin/bash
set -euo pipefail

PROJECT_DIR="$(cd "$(dirname "$0")" && pwd)"
cd "$PROJECT_DIR"

# 1. 编译 Release
swift build -c release

# 2. 确认二进制存在
BINARY=".build/release/SMPlan"
[ -f "$BINARY" ] || { echo "Build failed"; exit 1; }

# 3. 构建 .app bundle 骨架
APP_DIR="build/SMPlan.app"
rm -rf "$APP_DIR"
mkdir -p "$APP_DIR/Contents/MacOS"
mkdir -p "$APP_DIR/Contents/Resources"

# 4. 拷贝
cp "$BINARY" "$APP_DIR/Contents/MacOS/SMPlan"
cp Info.plist "$APP_DIR/Contents/Info.plist"
[ -f AppIcon.icns ] && cp AppIcon.icns "$APP_DIR/Contents/Resources/"

# 5. ad-hoc 代码签名（个人使用）
codesign --force --deep --sign - "$APP_DIR"

# 6. 输出路径
echo "✓ Built: $APP_DIR"
```

### 12.4 安装步骤
```
./build.sh
open build/SMPlan.app      # 首次启动，macOS 会询问权限
cp -r build/SMPlan.app /Applications/   # 可选：安装到 /Applications
```

**登录启动**（用户手动，可选）：
- 系统设置 > 通用 > 登录项 → 添加 SMPlan.app

### 12.5 gitignore 建议
```
.build/
.swiftpm/
build/
data/
*.xcodeproj/
```

---

## 13. 测试规格

### 13.1 `SchedulerTests`（必须全部通过）

| 测试用例 | 验证点 |
|---------|--------|
| `testEmptyPlan` | 空活动列表不崩溃 |
| `testSingleFlexFillsDay` | 单个 flex 活动扩展到填满全天 |
| `testTwoFlexEqualSplit` | 两个等权 flex 各占一半 |
| `testFlexCompressesProportionallyEqualWeight` | 等权时按 length 比例压缩 |
| `testWeightedCompressionHighWeightCutLess` | weight 3 的块被压得比 weight 1 的少 |
| `testActivityCompressedBelow15IsSkipped` | < 15min 标记 skipped |
| `testCascadingSkipThreeActivities` | §6.7 示例验证（A/B skip, C=40） |
| `testFixedAnchorsPartitionIntoSegments` | 多 Fixed 锚点正确切段 |
| `testRigidKeepsLengthUnderPressure` | Rigid 在压缩场景下保持 length |
| `testRigidOverAvailable` | 全 rigid 超限时保留原长，flex 变 0 |
| `testAllFixed` | 全 Fixed 按各自 fixedStart 放置，段间空隙正确 |
| `testFixedBeforeCursor` | Fixed.fixedStart < cursor 时该段活动 skipped |
| `testBeginRecalculatesRemaining` | Begin 后 cursor 移到 actualStart，剩余活动重排 |
| `testTerminateEarlyExpandsFuture` | 提前结束后续活动扩展 |
| `testTerminateLateCompressesFuture` | 超时结束后续活动压缩 |
| `testSkipManuallyRecalc` | 手动 skip 后时间回收 |
| `testSegmentExactlyFilled` | 分配结果每段严格等于 available |
| `testRoundingErrorAbsorbed` | 舍入误差被加到最大 flex 块 |

### 13.2 `JSONStorageTests`
| 用例 | 验证点 |
|------|--------|
| `testSaveLoadRoundTrip` | 所有字段保留（含 UUID、Date、weight） |
| `testAtomicWriteNoCorruption` | 模拟写入失败，原文件不被破坏 |
| `testListDatesSorted` | 多个日期文件返回排序列表 |
| `testMissingFileReturnsNil` | 加载不存在文件返回 nil，不抛错 |

### 13.3 `MarkdownExporterTests`
| 用例 | 验证点 |
|------|--------|
| `testExportNewFile` | 文件不存在时按模板创建 |
| `testExportPreservesUserSections` | 有用户反思的文件只更新 markers 之间 |
| `testExportMissingMarkers` | 无 markers 时追加三个 section |
| `testPlanBlockFormat` | Flags/weight/skip 行格式正确 |
| `testActualBlockDiff` | `+5` / `-15` 差异号正确 |
| `testChineseNamesNotCorrupted` | 中文名导出无乱码 |

### 13.4 手动集成测试检查表

- [ ] `swift test` 所有单元测试绿
- [ ] `./build.sh` 生成 `SMPlan.app`
- [ ] 双击 `.app` 启动，菜单栏出现图标
- [ ] 主窗口按 `a` 能添加活动
- [ ] 保存后退出重启，数据完整恢复
- [ ] 按 `b` 开始活动，菜单栏显示倒计时
- [ ] 关闭主窗口后，按 `⌘⌥Space` 唤回
- [ ] 切到 Chrome，按 `⌘⌥B` 能 Begin 下一活动
- [ ] 活动剩 5min 时系统通知弹出（含声音）
- [ ] 按 `e` 导出后，Obsidian 打开 `Daily/YYYY-MM-DD.md` 格式正确
- [ ] 二次编辑手写内容后再按 `e`，用户反思被保留

---

## 14. 实现阶段

### Phase 1：数据模型 + 算法（无 UI）
**交付物**：
- `Package.swift`
- `Sources/SMPlan/Models/{Activity,DayPlan,Enums}.swift`
- `Sources/SMPlan/Algorithm/{Scheduler,Segment}.swift`
- `Sources/SMPlan/Utilities/TimeUtils.swift`
- `Sources/SMPlan/Services/JSONStorage.swift`
- `Tests/SMPlanTests/SchedulerTests.swift`
- `Tests/SMPlanTests/JSONStorageTests.swift`
- 占位 `Sources/SMPlan/SMPlanApp.swift`（仅 `@main` stub）

**验收**：`swift test` 全绿，覆盖 §13.1、§13.2 全部用例。

### Phase 2：主窗口 UI
**交付物**：
- 完整 `SMPlanApp.swift`（`WindowGroup` + `@StateObject` AppState）
- `AppState.swift`（`@Observable`，持有当前 DayPlan + clock）
- `ViewModels/PlanViewModel.swift`（load/save/recalc 编排）
- `Views/{MainWindow,TimelineTable,ActivityRow,DayHeader,StatusBar}.swift`

**验收**：`swift run` 启动，今日计划显示，j/k 可导航，退出保存。

### Phase 3：编辑操作
**交付物**：
- `Views/EditActivitySheet.swift`
- `PlanViewModel` 扩展：`addActivity`、`deleteActivity`、`editActivity`、`splitActivity`、`mergeActivities`、`toggleFixed`、`toggleRigid`、`setWeight`、`moveActivity`
- 所有 §7.5 的键盘快捷键
- Undo/Redo 栈（单例 `UndoManager` 或自实现 snapshot stack）

**验收**：每个操作触发 recalc + 自动保存，撤销重做正确。

### Phase 4：执行追踪
**交付物**：
- `PlanViewModel.beginActivity(at:)`、`terminateCurrent()`、`skipActivity(at:)`
- Scheduler 的 re-schedule 路径（§6.2）
- 当前活动倒计时（`Timer.publish` + `@Observable`）
- 延迟/超时/损失统计实时刷新

**验收**：§13.4 手动测试的 Begin/Terminate 场景全部通过。

### Phase 5：菜单栏 + 通知 + 全局热键
**交付物**：
- `MenuBarExtra` + `Views/MenuBarContent.swift`
- `Services/NotificationService.swift`（权限 + 调度）
- `Services/HotKeyService.swift`（HotKey 库集成）
- Info.plist 的 `LSUIElement=true`

**验收**：§13.4 菜单栏、通知、全局热键场景全部通过。

### Phase 6：Obsidian 导出 + 打包
**交付物**：
- `Services/MarkdownExporter.swift`
- `Info.plist` 完整字段
- `build.sh` 脚本
- `Tests/SMPlanTests/MarkdownExporterTests.swift`

**验收**：§13.3 + §13.4 剩余测试全部通过。

---

## 15. 风险与缓解

| 风险 | 影响 | 缓解 |
|------|------|------|
| Swift 6 严格并发导致 `@MainActor` 隔离错误 | 编译失败 | 模型类型保持 `Sendable` + 值语义；UI 状态全部 `@MainActor` 内 |
| `MenuBarExtra` 在 macOS 14 的已知 bug（重复重建） | 倒计时抖动 | 用 `.menuBarExtraStyle(.window)` 并最小化内部 state 变动 |
| `UserNotifications` 权限被拒且静默 | 通知失效 | 启动检测 authorization 状态，UI 显式展示 |
| CJK 字符在 Table 列宽计算不准 | 文本截断难看 | 用 `.truncationMode(.tail)`，最长列宽设合理值 |
| JSON 写入竞争（快速连续 save） | 数据损坏 | `@MainActor` 内串行写入 + 原子 rename |
| HotKey 库与其他 app 冲突 | 热键无响应 | 偏好面板提供改键；无法全自动检测 |
| 跨午夜日程（dayEnd > 24:00） | 时间显示异常 | `TimeUtils.formatTime` 允许 h > 23；UI 显示 `25:30` 等 |
| 用户误删活动 | 数据丢失 | 单层 undo + 删除前提示（仅 `d` 无需提示，`⌘D` 才提示） |

---

## 16. 非规范性备注

- 所有字符串面向用户的文案在 Phase 1-6 内硬编码为中文（简体），未来可抽成 Localizable.strings
- App 图标：Phase 6 末尾前留空，可后续加 `AppIcon.icns`
- 偏好面板：Phase 1-6 内不做，`⌘,` 触发打开一个"Coming soon"占位
- 日志：不做文件日志，`print` 输出到 Console.app 即可
