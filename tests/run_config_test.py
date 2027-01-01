"""PULSE · Config 정합성 테스트 실행기.

Config.luau 원문과 config_consistency_test.luau를 하나의 Luau 청크로 합쳐
Luau CLI(luau)로 실행합니다. Roblox Studio는 필요 없습니다.

사용법:
    LUAU=/경로/luau python3 tests/run_config_test.py
    (LUAU를 지정하지 않으면 PATH에서 `luau`를 찾습니다.)

Windows PowerShell 예:
    $env:LUAU = "C:\\Tools\\luau\\luau.exe"
    python tests/run_config_test.py
"""

from __future__ import annotations

import os
import pathlib
import shutil
import subprocess
import sys

HERE = pathlib.Path(__file__).resolve().parent
CONFIG_PATH = HERE.parent / "src" / "shared" / "PulseShared" / "Config.luau"
CONSTANTS_PATH = HERE.parent / "src" / "shared" / "PulseShared" / "Constants.luau"
TEST_PATH = HERE / "config_consistency_test.luau"
COMBINED_PATH = HERE / "_combined_config_test.luau"


def find_luau() -> str:
    env = os.environ.get("LUAU")
    if env:
        return env
    found = shutil.which("luau")
    if found:
        return found
    # 개발 환경의 기본 위치(있으면 사용)
    fallback = HERE.parent.parent / "farm-life-tools" / "luau" / "luau"
    if fallback.is_file():
        return str(fallback)
    print("오류: luau 실행 파일을 찾을 수 없습니다. LUAU 환경 변수로 경로를 지정하세요.", file=sys.stderr)
    sys.exit(2)


def strip_strict_directive(source: str) -> str:
    lines = source.splitlines()
    if lines and lines[0].startswith("--!strict"):
        lines = lines[1:]
    return "\n".join(lines)


def main() -> int:
    config_source = CONFIG_PATH.read_text(encoding="utf-8")
    constants_source = CONSTANTS_PATH.read_text(encoding="utf-8")
    test_source = TEST_PATH.read_text(encoding="utf-8")

    combined = (
        "--!strict\n"
        "-- 자동 생성 파일 (run_config_test.py). 직접 고치지 마세요.\n"
        "local Config = (function()\n"
        + strip_strict_directive(config_source)
        + "\nend)()\n\n"
        "local Constants = (function()\n"
        + strip_strict_directive(constants_source)
        + "\nend)()\n\n"
        + strip_strict_directive(test_source)
        + "\n"
    )
    COMBINED_PATH.write_text(combined, encoding="utf-8")

    luau = find_luau()
    try:
        result = subprocess.run([luau, str(COMBINED_PATH)], cwd=str(HERE))
    finally:
        try:
            COMBINED_PATH.unlink()
        except OSError:
            pass
    return result.returncode


if __name__ == "__main__":
    sys.exit(main())
