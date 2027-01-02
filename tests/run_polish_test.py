"""PULSE · 6단계 완성도 · 플레이 경험 · 멀티플레이 안정성 검증 테스트 실행기.

Roblox Studio 없이 Luau CLI로 아래 모듈 원문을 그대로 읽어 하나의 청크로 합쳐 실행합니다.

  Types · Config · Constants · MapService · EnergyService · MovementService ·
  MatchService · ScoreService · CombatService · ActionService · LobbyService ·
  DataService · ShieldVisualService · SoundService(클라이언트) · AnimationController(클라이언트) ·
  HudController(클라이언트)

  · require(...) 문만 __M.xxx 참조로 바꿉니다(원문 수정 없음).
  · Roblox 런타임 최소 스텁(Vector3 · Vector2 · CFrame · Color3 · UDim2 · Enum · Instance.new 가짜
    인스턴스(Sound Play/Stop 포함) · TweenService 없음 · RunService.RenderStepped · SoundService 서비스 ·
    UserInputService · PlayerGui · 카메라 · task)을 함께 넣습니다.

사용법:
    python3 tests/run_polish_test.py
    (LUAU를 지정하지 않으면 PATH에서 `luau`를 찾습니다.)
"""

from __future__ import annotations

import os
import pathlib
import re
import shutil
import subprocess
import sys

HERE = pathlib.Path(__file__).resolve().parent
if str(HERE) not in sys.path:
    sys.path.insert(0, str(HERE))

import run_match_test as base  # noqa: E402  (같은 폴더의 5단계 실행기 스텁을 재사용)

ROOT = HERE.parent
SHARED = ROOT / "src" / "shared" / "PulseShared"
SERVER = ROOT / "src" / "server" / "PulseServer"
CLIENT = ROOT / "src" / "client" / "PulseClient"
TEST_PATH = HERE / "polish_stability_test.luau"
COMBINED_PATH = HERE / "_combined_polish_test.luau"

EXTRA_PREAMBLE = r"""
-- ===== 6단계 추가 스텁 (run_polish_test.py) =====
-- Vector2 · task · RunService · UserInputService · SoundService 서비스 · PlayerGui/LocalPlayer · 카메라
__instanceNewCount = 0
local __baseInstanceNew = Instance.new
Instance.new = function(className)
	__instanceNewCount += 1
	local obj = __baseInstanceNew(className)
	if className == "Sound" then
		obj.IsPlaying = false
		obj.TimePosition = 0
		obj.Volume = 1
		function obj:Play()
			self.IsPlaying = true
		end
		function obj:Stop()
			self.IsPlaying = false
		end
	end
	return obj
end

Vector2 = {
	new = function(x, y)
		return { X = x or 0, Y = y or 0 }
	end,
	zero = { X = 0, Y = 0 },
}

task = {
	wait = function(_seconds)
		return
	end,
	delay = function(_seconds, _fn)
		return
	end,
	spawn = function(fn)
		return fn()
	end,
}

__renderCallbacks = {}
__runService = {
	RenderStepped = {
		Connect = function(_self, fn)
			table.insert(__renderCallbacks, fn)
			return {
				Disconnect = function()
					return
				end,
			}
		end,
	},
}

__userInputService = {
	TouchEnabled = true,
}

__soundHost = newFakeInstance("SoundService")

__playerGui = newFakeInstance("PlayerGui")
__localPlayer = {
	UserId = 1,
	Name = "LocalPlayer",
	DisplayName = "LocalPlayer",
	_attributes = {},
}
function __localPlayer:WaitForChild(name)
	if name == "PlayerGui" then
		return __playerGui
	end
	return nil
end
function __localPlayer:FindFirstChild(name)
	if name == "PlayerGui" then
		return __playerGui
	end
	return nil
end
__players.LocalPlayer = __localPlayer

__workspace.CurrentCamera = {
	ViewportSize = Vector2.new(800, 420),
	GetPropertyChangedSignal = function(_self, _name)
		return {
			Connect = function()
				return {
					Disconnect = function()
						return
					end,
				}
			end,
		}
	end,
}

local __baseGetService = game.GetService
game.GetService = function(self, serviceName)
	if serviceName == "SoundService" then
		return __soundHost
	elseif serviceName == "RunService" then
		return __runService
	elseif serviceName == "UserInputService" then
		return __userInputService
	elseif serviceName == "TweenService" then
		return {
			Create = function(_self, _instance, _info, _goals)
				return {
					Play = function()
						return
					end,
					Cancel = function()
						return
					end,
				}
			end,
		}
	end
	return __baseGetService(self, serviceName)
end
"""

REQUIRE_REPLACEMENTS = base.REQUIRE_REPLACEMENTS + [
    ("require(script.Parent.ShieldVisualService)", "__M.ShieldVisualService"),
    ("require(script.Parent.SoundService)", "__M.SoundService"),
]

MODULES = [
    ("Types", SHARED / "Types.luau", False),
    ("Config", SHARED / "Config.luau", False),
    ("Constants", SHARED / "Constants.luau", False),
    ("MapService", SERVER / "MapService.luau", True),
    ("EnergyService", SERVER / "EnergyService.luau", True),
    ("MovementService", SERVER / "MovementService.luau", True),
    ("MatchService", SERVER / "MatchService.luau", True),
    ("ScoreService", SERVER / "ScoreService.luau", True),
    ("CombatService", SERVER / "CombatService.luau", True),
    ("ActionService", SERVER / "ActionService.luau", True),
    ("LobbyService", SERVER / "LobbyService.luau", True),
    ("DataService", SERVER / "DataService.luau", True),
    ("ShieldVisualService", SERVER / "ShieldVisualService.luau", True),
    ("SoundService", CLIENT / "SoundService.luau", True),
    ("AnimationController", CLIENT / "AnimationController.luau", True),
    ("HudController", CLIENT / "HudController.luau", True),
]


def find_luau() -> str:
    env = os.environ.get("LUAU")
    if env:
        return env
    found = shutil.which("luau")
    if found:
        return found
    fallback = ROOT.parent / "farm-life-tools" / "luau" / "luau"
    if fallback.is_file():
        return str(fallback)
    print("오류: luau 실행 파일을 찾을 수 없습니다. LUAU 환경 변수로 경로를 지정하세요.", file=sys.stderr)
    sys.exit(2)


def strip_module_header(source: str) -> str:
    lines = source.splitlines()
    if lines and lines[0].startswith("--!strict"):
        lines = lines[1:]
    text = "\n".join(lines)
    text = re.sub(r"^export type ", "type ", text, flags=re.MULTILINE)
    if re.search(r"^export ", text, flags=re.MULTILINE):
        raise SystemExit("여러 줄 export 선언이 남아 있습니다 — 한 줄 export type으로 써 주세요.")
    return text


def wrap_module(name: str, path: pathlib.Path, replace_requires: bool) -> str:
    source = strip_module_header(path.read_text(encoding="utf-8"))
    if replace_requires:
        for old, new in REQUIRE_REPLACEMENTS:
            source = source.replace(old, new)
        leftover = re.search(r"require\((ReplicatedStorage|script)", source)
        if leftover:
            raise SystemExit(f"{path.name}: 치환되지 않은 require 가 남아 있습니다: {leftover.group(0)}")
    return f"__M.{name} = (function()\n{source}\nend)()\n"


def main() -> int:
    parts = [
        "--!strict",
        "-- 자동 생성 파일 (run_polish_test.py). 직접 고치지 마세요.",
        base.PREAMBLE,
        EXTRA_PREAMBLE,
        "local __M = {}\n",
    ]
    for name, path, replace_requires in MODULES:
        parts.append(wrap_module(name, path, replace_requires))

    test_source = TEST_PATH.read_text(encoding="utf-8")
    if test_source.splitlines() and test_source.splitlines()[0].startswith("--!strict"):
        test_source = "\n".join(test_source.splitlines()[1:])
    parts.append(test_source)

    COMBINED_PATH.write_text("\n".join(parts) + "\n", encoding="utf-8")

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
