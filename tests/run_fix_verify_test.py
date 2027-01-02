"""PULSE · 6단계 수정(v0.6.1-phase6) 검증 테스트 실행기.

Roblox Studio 없이 Luau CLI로 아래 모듈 원문을 그대로 읽어 하나의 청크로 합쳐 실행합니다.

  공용: Types · Config · Constants
  서버: MapService · EnergyService · MovementService · MatchService · ScoreService ·
        CombatService · ActionService
  클라이언트: CameraController · InputController · HudController · LobbyController · ResultController

  · run_polish_test.py의 스텁(PREAMBLE + EXTRA_PREAMBLE)을 그대로 재사용하고,
    이 파일의 FIX_PREAMBLE에서 Vector2 연산 · 입력/이벤트 시그널 · RenderStepped 연결 해제 ·
    카메라 속성 · 로컬 플레이어 Character/CharacterAdded를 보강합니다.
  · UI 코드의 조작법 안내 문자열이 남아 있는지 Python으로 소스(주석·print/warn/log 제외)를
    스캔해 결과를 __SOURCE_GUIDANCE_FINDINGS로 테스트 청크에 넘깁니다.

사용법:
    LUAU=/경로/luau python3 tests/run_fix_verify_test.py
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

import run_match_test as base  # noqa: E402
import run_polish_test as polish  # noqa: E402

ROOT = HERE.parent
SHARED = ROOT / "src" / "shared" / "PulseShared"
SERVER = ROOT / "src" / "server" / "PulseServer"
CLIENT = ROOT / "src" / "client" / "PulseClient"
TEST_PATH = HERE / "fix_verify_test.luau"
COMBINED_PATH = HERE / "_combined_fix_verify_test.luau"

# 화면에 표시되던 조작법 안내·이동 상태 문구 (UI 코드에서 완전히 삭제되어야 함)
BANNED_UI_PATTERNS = [
    "WASD",
    "Shift 달리기",
    "Q 대시",
    "E 실드",
    "좌클릭",
    "Space 점프",
    "1/2/3 무기",
    "Q / 대시 버튼",
    "E / 실드 버튼",
    "KeyHintLabel",
    "MovementLabel",
    "이동: 걷기",
    "이동: 달리기",
    "이동: 대시",
    "이동: 공중",
    "setMovementState",
    "HintLabel",
    "LobbyHint",
    "인원이 모이면 자동으로",
    "가운데 무대에서 캐릭터가",
    "이동 상태 문구",
    "CameraType.Scriptable",
]

FIX_PREAMBLE = r"""
-- ===== 6단계 수정 검증 추가 스텁 (run_fix_verify_test.py) =====
-- 1) Vector2 산술 (조이스틱 updateJoystick 계산용)
local __V2Meta = {}
__V2Meta.__index = function(v, key)
	if key == "Magnitude" then
		return math.sqrt(v.X * v.X + v.Y * v.Y)
	end
	return nil
end
__V2Meta.__add = function(a, b)
	return setmetatable({ X = a.X + b.X, Y = a.Y + b.Y }, __V2Meta)
end
__V2Meta.__sub = function(a, b)
	return setmetatable({ X = a.X - b.X, Y = a.Y - b.Y }, __V2Meta)
end
__V2Meta.__mul = function(a, b)
	if type(b) == "number" then
		return setmetatable({ X = a.X * b, Y = a.Y * b }, __V2Meta)
	end
	return setmetatable({ X = a.X * b.X, Y = a.Y * b.Y }, __V2Meta)
end
__V2Meta.__div = function(a, b)
	if type(b) == "number" then
		return setmetatable({ X = a.X / b, Y = a.Y / b }, __V2Meta)
	end
	return setmetatable({ X = a.X / b.X, Y = a.Y / b.Y }, __V2Meta)
end
Vector2 = {
	new = function(x, y)
		return setmetatable({ X = x or 0, Y = y or 0 }, __V2Meta)
	end,
	zero = setmetatable({ X = 0, Y = 0 }, __V2Meta),
}

-- 2) Fake 시그널 (InputBegan·Activated·CharacterAdded 등)
local function __makeSignal()
	local sig = { _handlers = {} }
	function sig:Connect(fn)
		table.insert(self._handlers, fn)
		return {
			Disconnect = function()
				for i = #sig._handlers, 1, -1 do
					if sig._handlers[i] == fn then
						table.remove(sig._handlers, i)
					end
				end
			end,
		}
	end
	return sig
end
function __fireSignal(obj, name, ...)
	local sig = obj[name]
	if sig == nil or sig._handlers == nil then
		return
	end
	local snapshot = table.clone(sig._handlers)
	for _, fn in ipairs(snapshot) do
		fn(...)
	end
end
__signalNames = { "InputBegan", "InputEnded", "Activated", "CharacterAdded" }

local __baseNewAfterPolish = Instance.new
Instance.new = function(className)
	local obj = __baseNewAfterPolish(className)
	if obj.Name == nil or obj.Name == "" then
		obj.Name = className
	end
	if obj.Visible == nil then
		obj.Visible = true
	end
	obj.AbsolutePosition = Vector2.new(0, 0)
	obj.AbsoluteSize = Vector2.new(0, 0)
	for _, ev in ipairs(__signalNames) do
		if obj[ev] == nil then
			obj[ev] = __makeSignal()
		end
	end
	if className == "ScreenGui" then
		obj.Enabled = true
	end
	if className == "Humanoid" then
		obj.Health = 100
		obj.MaxHealth = 100
		obj.WalkSpeed = 16
		obj.JumpPower = 50
		obj.UseJumpPower = true
		obj.Jump = false
		obj.FloorMaterial = Enum.Material.Plastic
		obj.MoveDirection = Vector3.zero
		obj.lastMove = nil
		function obj:Move(moveVector, _relative)
			self.lastMove = moveVector
		end
	end
	return obj
end

-- 3) UserInputService 시그널 보강
__userInputService.TouchEnabled = true
__userInputService.InputBegan = __makeSignal()
__userInputService.InputEnded = __makeSignal()
__userInputService.WindowFocusReleased = __makeSignal()
__userInputService.TouchMoved = __makeSignal()
__userInputService.TouchEnded = __makeSignal()

-- 4) task.defer
task.defer = function(fn)
	return fn()
end

-- 5) RenderStepped 연결 해제 지원 (destroy 뒤 옛 콜백이 남지 않게)
__renderEntries = {}
__runService.RenderStepped = {
	Connect = function(_self, fn)
		local entry = { fn = fn, active = true }
		table.insert(__renderEntries, entry)
		return {
			Disconnect = function()
				entry.active = false
			end,
		}
	end,
}
function __runRender(dt)
	for _, entry in ipairs(__renderEntries) do
		if entry.active then
			entry.fn(dt)
		end
	end
end

-- 6) 카메라 속성 보강 (CameraController 검증용)
__workspace.CurrentCamera.CameraType = "Custom"
__workspace.CurrentCamera.CameraSubject = nil
__workspace.CurrentCamera.CFrame = CFrame.new(0, 0, 0)

-- 6-1) 6.2: Lighting 서비스 스텁 (로비 주간 조명 ↔ 매치 아레나 조명 전환 검증용)
__lighting = newFakeInstance("Lighting")
__lighting.Name = "Lighting"
__lighting.Brightness = 2
__lighting.ClockTime = 14
__lighting.Ambient = Color3.new(0.35, 0.39, 0.47)
__lighting.OutdoorAmbient = Color3.new(0.5, 0.55, 0.62)
__lighting.FogColor = Color3.new(0.72, 0.76, 0.84)
__lighting.FogStart = 0
__lighting.FogEnd = 100000
__lighting.GlobalShadows = true
__lighting.EnvironmentDiffuseScale = 0
__lighting.EnvironmentSpecularScale = 0
do
	local __baseGetServiceAfterPolish = game.GetService
	game.GetService = function(self, serviceName)
		if serviceName == "Lighting" then
			return __lighting
		end
		return __baseGetServiceAfterPolish(self, serviceName)
	end
end

-- 6-3) 6.3: UIGradient ColorSequence 스텁 (PLAY 버튼 시안→블루 그라데이션 검증)
ColorSequenceKeypoint = {
	new = function(time, color)
		return { Time = time, Value = color }
	end,
}
ColorSequence = {
	new = function(...)
		local args = { ... }
		if #args == 1 and type(args[1]) == "table" then
			return { Keypoints = args[1] }
		end
		return { Keypoints = args }
	end,
}

-- 7) 로컬 플레이어 보강 (Character · CharacterAdded · 속성)
__localPlayer._attributes = {}
__localPlayer.Character = nil
__localPlayer.CharacterAdded = __makeSignal()
function __localPlayer:GetAttribute(key)
	return rawget(self, "_attributes")[key]
end
function __localPlayer:SetAttribute(key, value)
	rawget(self, "_attributes")[key] = value
end
"""

REQUIRE_REPLACEMENTS = polish.REQUIRE_REPLACEMENTS + []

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
    ("SoundService", CLIENT / "SoundService.luau", True),
    ("CameraController", CLIENT / "CameraController.luau", False),
    ("InputController", CLIENT / "InputController.luau", True),
    ("HudController", CLIENT / "HudController.luau", True),
    ("LobbyController", CLIENT / "LobbyController.luau", True),
    ("ResultController", CLIENT / "ResultController.luau", True),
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


def strip_comments(text: str) -> str:
    """--[[ ... ]] 블록 주석과 -- 줄 주석을 제거합니다(문자열 안은 보존)."""
    text = re.sub(r"--\[\[.*?\]\]", "", text, flags=re.S)
    out = []
    for line in text.splitlines():
        res = []
        in_str = None
        i = 0
        while i < len(line):
            ch = line[i]
            if in_str is not None:
                res.append(ch)
                if ch == in_str and (i == 0 or line[i - 1] != "\\"):
                    in_str = None
            else:
                if ch in ('"', "'"):
                    in_str = ch
                    res.append(ch)
                elif line.startswith("--", i):
                    break
                else:
                    res.append(ch)
            i += 1
        out.append("".join(res))
    return "\n".join(out)


def strip_calls(text: str, names=("print", "warn", "log")) -> str:
    """print(...) · warn(...) · log(...) 호출을 괄호 균형을 맞춰 제거합니다(Output 로그는 화면 표시가 아님)."""
    out = []
    i = 0
    n = len(text)
    while i < n:
        matched = None
        for nm in names:
            if text.startswith(nm + "(", i) and (i == 0 or not (text[i - 1].isalnum() or text[i - 1] == "_")):
                matched = nm
                break
        if matched is not None:
            j = i + len(matched) + 1
            depth = 1
            in_str = None
            while j < n and depth > 0:
                ch = text[j]
                if in_str is not None:
                    if ch == in_str and text[j - 1] != "\\":
                        in_str = None
                else:
                    if ch in ('"', "'"):
                        in_str = ch
                    elif ch == "(":
                        depth += 1
                    elif ch == ")":
                        depth -= 1
                j += 1
            out.append("\n" * text[i:j].count("\n"))
            i = j
        else:
            out.append(text[i])
            i += 1
    return "".join(out)


SHOP_BANNED_PATTERNS = ["구매", "스킨", "가격", "장착", "상점", "보석", "젬", "다이아", "코인", "캐시", "보상", "랭킹"]


def scan_shop_strings() -> list:
    """6.3: 로비 UI 코드(주석·print/warn/log 제외)에 구매·스킨·가격 같은 상점 문구가 남아 있는지 스캔합니다."""
    findings = []
    for path in sorted(CLIENT.glob("*.luau")):
        code = strip_calls(strip_comments(path.read_text(encoding="utf-8")))
        for token in SHOP_BANNED_PATTERNS:
            idx = code.find(token)
            if idx >= 0:
                line_no = code[:idx].count("\n") + 1
                findings.append(f"{path.name}:{line_no}:{token}")
    return findings


def scan_guidance_strings() -> list:
    findings = []
    for path in sorted(CLIENT.glob("*.luau")):
        if path.name == "CameraController.luau":
            continue
        code = strip_calls(strip_comments(path.read_text(encoding="utf-8")))
        for token in BANNED_UI_PATTERNS:
            idx = code.find(token)
            if idx >= 0:
                line_no = code[:idx].count("\n") + 1
                findings.append(f"{path.name}:{line_no}:{token}")
    return findings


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
    findings = scan_guidance_strings()
    findings_lua = " ".join('"' + item.replace('"', "'") + '",' for item in findings)
    shop_findings = scan_shop_strings()
    shop_findings_lua = " ".join('"' + item.replace('"', "'") + '",' for item in shop_findings)
    parts = [
        "--!strict",
        "-- 자동 생성 파일 (run_fix_verify_test.py). 직접 고치지 마세요.",
        base.PREAMBLE,
        polish.EXTRA_PREAMBLE,
        FIX_PREAMBLE,
        f"__SOURCE_GUIDANCE_FINDINGS = {{ {findings_lua} }}\n",
        f"__SOURCE_SHOP_FINDINGS = {{ {shop_findings_lua} }}\n",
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
