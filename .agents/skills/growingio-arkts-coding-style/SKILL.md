---
name: growingio-arkts-coding-style
description: Use when writing or reviewing ArkTS (.ets/.ts) files in this project, or when fixing ArkTS compiler rule violations
---

# GrowingIO ArkTS 编码规范

编写或修复 `.ets` / `.ts` 代码时遵循以下严格模式约束（以 `hvigor` ArkTS 编译器实际输出为准，不以标准 TypeScript 经验猜测）。

## ArkTS 语法红线速查

| 类别 | 禁止写法 | 合规写法 |
|------|----------|----------|
| 类型系统 | `any`、`unknown`、交叉/条件/映射类型、`typeof` 类型查询 | 显式具名接口/类、联合类型（如 `string \| undefined`） |
| 类型断言 | `<T>value`、索引访问类型 | `value as T`、显式类型别名 |
| 对象访问 | 索引签名、`obj['key']`、运行时增删属性、`delete`、`in`、无类型字面量 | 预声明字段的具名类/接口，动态键值统一用 `Map` |
| 解构语法 | 对象/数组解构赋值、解构形参 | 逐个属性或下标显式赋值 |
| 函数与并发 | 函数表达式、嵌套函数声明、生成器、独立函数中使用 `this` | 箭头函数、类方法；`TaskPool` 任务加 `@Concurrent` 且回调不依赖 `this` |
| 变量与循环 | `var`、`for..in`、`with` | `let` / `const`、`for..of` 或索引循环 |
| 类声明 | `constructor(private x: string)`、`#private`、类表达式、`implements` 类 | 类体先显式声明字段再在构造函数赋值、`private`、`implements` 接口 |
| 异常处理 | `catch (e: Type)`、throw 字符串或普通对象 | `catch (e)`、`throw new Error(...)` |

补充约定：函数返回另一个函数调用结果时显式声明返回类型；不为了绕过编译错误引入 `any` 或私自添加第三方依赖。

## 代码格式约定

- 保持所在文件既有缩进、import 分组顺序与成员排列，不顺手重排无关代码。
- 行宽 ≤ 120 字符；字符串用单引号，模板字符串用反引号。
- 命名：类/接口/枚举/类型别名 `PascalCase`；方法/字段/变量 `camelCase`；常量 `UPPER_SNAKE_CASE`。
- 新增源码文件须包含项目标准 Apache 2.0 许可证头。
