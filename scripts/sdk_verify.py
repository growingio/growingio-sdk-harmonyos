#!/usr/bin/env python3
from __future__ import annotations
"""
sdk_verify.py

GrowingIO HarmonyOS SDK 静默构建与单测验证包装器（面向 AI Agent 与本地快速自查）。
目的：
  1. 吞掉 hvigor 数百行构建进度噪音，成功时仅输出 1~2 行结果摘要（含产物大小），大幅节省上下文 Token。
  2. 解决 hvigor `BUILD SUCCESSFUL` 掩盖 Hypium 单测断言失败的问题：显式解析用例通过/失败统计并返回准确退出码。
  3. 失败时仅截取关键编译错误（ArkTSCompilerError / ERROR）与失败断言堆栈，完整原始日志落盘至 /tmp 备查。

用法：
  python3 scripts/sdk_verify.py build [GrowingAnalytics|GrowingToolsKit|entry|entry_wearable|all] [--release]
  python3 scripts/sdk_verify.py test [GrowingAnalytics]
  python3 scripts/sdk_verify.py obfuscation
  python3 scripts/sdk_verify.py all
"""

import argparse
import os
import re
import shutil
import subprocess
import sys
import time
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parent.parent
DEVECO_TOOLS = Path(
    os.environ.get("DEVECO_TOOLS_DIR", "/Applications/DevEco-Studio.app/Contents/tools")
)
ANSI_RE = re.compile(r"\x1B\[[0-?]*[ -/]*[@-~]")

MODULE_CONFIG = {
    "GrowingAnalytics": {
        "task": "assembleHar",
        "extra_args": [],
        "artifacts": [
            "GrowingAnalytics/build/default/outputs/default/GrowingAnalytics-signed.har",
            "GrowingAnalytics/build/default/outputs/default/GrowingAnalytics.har",
        ],
    },
    "GrowingToolsKit": {
        "task": "assembleHar",
        "extra_args": [],
        "artifacts": [
            "GrowingToolsKit/build/default/outputs/default/GrowingToolsKit-signed.har",
            "GrowingToolsKit/build/default/outputs/default/GrowingToolsKit.har",
        ],
    },
    "entry": {
        "task": "assembleHap",
        "extra_args": ["-p", "requiredDeviceType=phone"],
        "artifacts": [
            "entry/build/default/outputs/default/entry-default-signed.hap",
            "entry/build/default/outputs/default/entry-default-unsigned.hap",
        ],
    },
    "entry_wearable": {
        "task": "assembleHap",
        "extra_args": ["-p", "requiredDeviceType=wearable"],
        "artifacts": [
            "entry_wearable/build/default/outputs/default/entry_wearable-default-signed.hap",
            "entry_wearable/build/default/outputs/default/entry_wearable-default-unsigned.hap",
        ],
    },
}


def strip_ansi(text: str) -> str:
    return ANSI_RE.sub("", text)


def resolve_toolchain() -> tuple[str, str, str | None]:
    node_bin = os.environ.get("NODE_BIN") or str(DEVECO_TOOLS / "node/bin/node")
    hvigorw_js = os.environ.get("HVIGORW_JS") or str(DEVECO_TOOLS / "hvigor/bin/hvigorw.js")
    ohpm_bin = os.environ.get("OHPM_BIN") or str(DEVECO_TOOLS / "ohpm/bin/ohpm")

    if not Path(node_bin).exists():
        node_bin = shutil.which("node") or ""
    if not Path(hvigorw_js).exists():
        hvigorw_js = shutil.which("hvigorw") or ""
    if not Path(ohpm_bin).exists():
        ohpm_bin = shutil.which("ohpm")

    if not node_bin or not hvigorw_js:
        print(
            "❌ 未找到 DevEco Studio 工具链 (node / hvigorw.js)。"
            "请检查 /Applications/DevEco-Studio.app 或设置 DEVECO_TOOLS_DIR。",
            file=sys.stderr,
        )
        sys.exit(2)
    return node_bin, hvigorw_js, ohpm_bin


def ensure_oh_modules(node_bin: str, ohpm_bin: str | None, verbose: bool = False) -> None:
    root_oh = REPO_ROOT / "oh_modules"
    ga_oh = REPO_ROOT / "GrowingAnalytics/oh_modules"
    if root_oh.exists() and ga_oh.exists():
        return
    if not ohpm_bin:
        print("⚠️ 检测到缺少 oh_modules 且未找到 ohpm，请先在仓库根目录执行 ohpm install --all", file=sys.stderr)
        return
    env = os.environ.copy()
    node_dir = str(Path(node_bin).parent)
    env["PATH"] = f"{node_dir}:{env.get('PATH', '')}"
    proc = subprocess.run(
        [ohpm_bin, "install", "--all"],
        cwd=REPO_ROOT,
        env=env,
        stdout=subprocess.PIPE,
        stderr=subprocess.STDOUT,
        text=True,
    )
    if proc.returncode != 0:
        log_path = save_log("ohpm_install", proc.stdout)
        print(f"❌ ohpm install --all 失败 (详见 {log_path}):")
        print("\n".join(strip_ansi(proc.stdout).splitlines()[-25:]))
        sys.exit(proc.returncode)
    if verbose:
        print("📦 ohpm install --all 完成")


def save_log(tag: str, content: str) -> Path:
    log_path = Path("/tmp") / f"gio_harmony_verify_{tag}.log"
    log_path.write_text(strip_ansi(content), encoding="utf-8")
    return log_path


def extract_error_lines(clean_out: str, max_lines: int = 45) -> str:
    lines = clean_out.splitlines()
    picked: list[str] = []
    capture_window = 0
    error_markers = (
        "ERROR:",
        " hvigor ERROR:",
        "ArkTSCompilerError",
        "COMPILE RESULT:FAIL",
        "SyntaxError",
        "TypeError",
        "ReferenceError",
        "Cannot find ",
    )
    for line in lines:
        s = line.rstrip()
        if any(m in s for m in error_markers):
            picked.append(s)
            capture_window = 4
        elif capture_window > 0 and s:
            if s.startswith("> hvigor INFO") or s.startswith("> hvigor WARN"):
                capture_window = 0
                continue
            picked.append(s)
            capture_window -= 1

    if not picked:
        tail = [
            l.rstrip()
            for l in lines
            if l.strip() and not l.startswith("> hvigor DEBUG") and not l.startswith("DEBUG:")
        ][-25:]
        return "\n".join(tail)
    return "\n".join(picked[:max_lines])


def run_hvigor(node_bin: str, hvigorw_js: str, args: list[str], tag: str, verbose: bool) -> tuple[int, str, Path, float]:
    env = os.environ.copy()
    node_dir = str(Path(node_bin).parent)
    env["PATH"] = f"{node_dir}:{env.get('PATH', '')}"
    cmd = [node_bin, hvigorw_js] + args
    t0 = time.monotonic()
    proc = subprocess.run(
        cmd,
        cwd=REPO_ROOT,
        env=env,
        stdout=subprocess.PIPE,
        stderr=subprocess.STDOUT,
        text=True,
    )
    elapsed = time.monotonic() - t0
    clean = strip_ansi(proc.stdout)
    log_path = save_log(tag, clean)
    if verbose:
        print(clean)
    return proc.returncode, clean, log_path, elapsed


def cmd_build(modules: list[str], release: bool, verbose: bool) -> int:
    node_bin, hvigorw_js, ohpm_bin = resolve_toolchain()
    ensure_oh_modules(node_bin, ohpm_bin, verbose=verbose)

    targets = ["GrowingAnalytics", "GrowingToolsKit", "entry"] if "all" in modules else modules
    for mod in targets:
        if mod not in MODULE_CONFIG:
            print(f"❌ 未知模块 '{mod}'，可选: {', '.join(MODULE_CONFIG)} 或 all", file=sys.stderr)
            return 2
        cfg = MODULE_CONFIG[mod]
        hvigor_args = [
            "--mode",
            "module",
            "-p",
            "product=default",
            "-p",
            f"module={mod}@default",
        ]
        if release:
            hvigor_args += ["-p", "buildMode=release"]
        hvigor_args += cfg["extra_args"] + [
            cfg["task"],
            "--analyze=normal",
            "--parallel",
            "--incremental",
            "--daemon",
        ]
        rc, clean, log_path, elapsed = run_hvigor(
            node_bin, hvigorw_js, hvigor_args, f"build_{mod}", verbose
        )
        ok = rc == 0 and "BUILD SUCCESSFUL" in clean and "BUILD FAILED" not in clean
        artifact_info = ""
        found_artifact = None
        for rel in cfg["artifacts"]:
            p = REPO_ROOT / rel
            if p.exists():
                found_artifact = p
                size_kb = p.stat().st_size / 1024.0
                artifact_info = f" | {p.name} ({size_kb:.1f} KB)"
                break

        if not ok or found_artifact is None:
            print(f"❌ [{mod}] 构建失败 ({elapsed:.1f}s) — 完整日志: {log_path}")
            print(extract_error_lines(clean))
            return 1

        mode_str = "release" if release else "debug/default"
        print(f"✅ [{mod}] 构建通过 ({mode_str}, {elapsed:.1f}s){artifact_info}")
    return 0


def parse_test_result_file(result_file: Path) -> dict | None:
    """
    解析 DevEco / Hvigor 生成的 <Module>/.test/default/intermediates/test/coverage_data/test_result.txt。
    结构示例：
      class=SuiteName
      test=用例名称
      result=Success (或错误信息 + result=Fail / Error)
      ...
      Tests run: 479, Failure: 0, Error: 0, Pass: 479, Ignore: 0
    """
    if not result_file.exists():
        return None

    text = result_file.read_text(encoding="utf-8", errors="replace")
    m = re.search(
        r"Tests\s+run:\s*(\d+),\s*Failure:\s*(\d+),\s*Error:\s*(\d+),\s*Pass:\s*(\d+),\s*Ignore:\s*(\d+)",
        text,
        re.IGNORECASE,
    )
    if not m:
        return None

    total = int(m.group(1))
    failure = int(m.group(2))
    error = int(m.group(3))
    passed = int(m.group(4))
    ignored = int(m.group(5))

    current_class = ""
    current_test = ""
    extra_lines: list[str] = []
    failed_cases: list[str] = []

    def flush_case(res_status: str) -> None:
        if res_status not in ("Success", "Ignore"):
            detail = f"  • [{current_class}] {current_test} -> {res_status}"
            if extra_lines:
                detail += "\n    " + "\n    ".join(extra_lines[:6])
            failed_cases.append(detail)

    for raw in text.splitlines():
        line = raw.strip()
        if not line or line.startswith("Tests run:"):
            continue
        if line.startswith("class="):
            current_class = line[len("class=") :]
            current_test = ""
            extra_lines = []
        elif line.startswith("test="):
            current_test = line[len("test=") :]
            extra_lines = []
        elif line.startswith("result="):
            status = line[len("result=") :]
            flush_case(status)
            extra_lines = []
        else:
            extra_lines.append(line)

    return {
        "total": total,
        "passed": passed,
        "failed": failure,
        "error": error,
        "ignored": ignored,
        "fail_details": failed_cases[:25],
    }


def cmd_test(module: str, baseline_failures: int, verbose: bool) -> int:
    node_bin, hvigorw_js, ohpm_bin = resolve_toolchain()
    ensure_oh_modules(node_bin, ohpm_bin, verbose=verbose)

    result_file = (
        REPO_ROOT
        / module
        / ".test/default/intermediates/test/coverage_data/test_result.txt"
    )
    # 清理旧结果文件，防止编译或执行中断时误读历史缓存
    if result_file.exists():
        result_file.unlink()

    hvigor_args = [
        "test",
        "--mode",
        "module",
        "-p",
        f"module={module}@default",
        "-p",
        "product=default",
    ]
    rc, clean, log_path, elapsed = run_hvigor(
        node_bin, hvigorw_js, hvigor_args, f"test_{module}", verbose
    )

    if rc != 0 or "BUILD FAILED" in clean:
        print(f"❌ [{module}] 单测编译或执行失败 ({elapsed:.1f}s) — 完整日志: {log_path}")
        print(extract_error_lines(clean))
        return 1

    stats = parse_test_result_file(result_file)
    if stats is None:
        print(
            f"❌ [{module}] hvigor 执行完毕 ({elapsed:.1f}s)，但未生成有效测试报告 ({result_file}) — 日志: {log_path}"
        )
        print(extract_error_lines(clean))
        return 1

    total = stats["total"]
    passed = stats["passed"]
    failed = stats["failed"] + stats["error"]
    ignored = stats["ignored"]

    if failed > baseline_failures:
        print(
            f"❌ [{module}] Hypium 单测存在失败 ({elapsed:.1f}s): "
            f"total={total}, passed={passed}, failed={failed}, ignored={ignored} — 报告: {result_file}"
        )
        if stats["fail_details"]:
            print("\n".join(stats["fail_details"]))
        return 1

    note = f" (含 {failed} 个允许的基线失败)" if failed > 0 else ""
    ignore_note = f", {ignored} ignored" if ignored > 0 else ""
    print(f"✅ [{module}] Hypium 单测通过 ({elapsed:.1f}s): {passed}/{total} passed{ignore_note}{note}")
    return 0


def cmd_obfuscation(strict: bool = True) -> int:
    script = REPO_ROOT / "scripts/check_obfuscation_rules.py"
    cmd = [sys.executable, str(script)]
    if strict:
        cmd.append("--strict")
    proc = subprocess.run(cmd, cwd=REPO_ROOT, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
    clean = strip_ansi(proc.stdout).strip()
    if proc.returncode == 0:
        first_line = clean.splitlines()[-1] if clean else "混淆规则已同步"
        print(f"✅ [obfuscation] {first_line}")
        return 0
    print("❌ [obfuscation] 混淆规则检查未通过:")
    print(clean)
    return proc.returncode


def main() -> int:
    parser = argparse.ArgumentParser(description="GrowingIO HarmonyOS SDK 静默构建与单测验证工具")
    sub = parser.add_subparsers(dest="action", required=True)

    p_build = sub.add_parser("build", help="构建指定模块 HAR/HAP")
    p_build.add_argument(
        "modules",
        nargs="*",
        default=["GrowingAnalytics"],
        help="模块名: GrowingAnalytics | GrowingToolsKit | entry | entry_wearable | all",
    )
    p_build.add_argument("--release", action="store_true", help="使用 release 模式构建")
    p_build.add_argument("--verbose", action="store_true", help="输出原始 hvigor 日志")

    p_test = sub.add_parser("test", help="运行模块 Hypium 本地单测并解析真实结果")
    p_test.add_argument("module", nargs="?", default="GrowingAnalytics", help="默认 GrowingAnalytics")
    p_test.add_argument(
        "--allow-baseline-failures",
        type=int,
        default=0,
        help="允许的已知既有失败用例数（默认 0，严格要求全部通过或显式指定）",
    )
    p_test.add_argument("--verbose", action="store_true", help="输出原始 hvigor 日志")

    sub.add_parser("obfuscation", help="检查公开 API 与混淆保留规则同步状态")

    p_all = sub.add_parser("all", help="依次运行全模块构建、Hypium 单测与混淆检查")
    p_all.add_argument("--allow-baseline-failures", type=int, default=0)
    p_all.add_argument("--verbose", action="store_true")

    args = parser.parse_args()

    if args.action == "build":
        return cmd_build(args.modules, release=args.release, verbose=args.verbose)
    if args.action == "test":
        return cmd_test(
            args.module,
            baseline_failures=args.allow_baseline_failures,
            verbose=args.verbose,
        )
    if args.action == "obfuscation":
        return cmd_obfuscation(strict=True)
    if args.action == "all":
        rc = cmd_build(["all"], release=False, verbose=args.verbose)
        if rc != 0:
            return rc
        rc = cmd_test("GrowingAnalytics", baseline_failures=args.allow_baseline_failures, verbose=args.verbose)
        if rc != 0:
            return rc
        return cmd_obfuscation(strict=True)
    return 2


if __name__ == "__main__":
    sys.exit(main())
