"""PULSE · 2단계 이동·대시 로직 테스트 실행기.

Roblox Studio 없이 Luau CLI로 EnergyService.luau + MovementService.luau 원문을
최소 Roblox 스텁(Vector3 · CFrame · Enum · RaycastParams · 가짜 Part/Humanoid/Player)과
하나의 청크로 합쳐 실행합니다.

  · Config · Constants · Types · EnergyService · MovementService 원문을 그대로 읽어
    require(...) 문만 __M.xxx 참조로 바꿉니다(원문 수정 없음).
  · Raycast는 __workspace.Raycast 스텁을 테스트가 바꿔 끼워 벽 거리 클램프를 검증합니다.

사용법:
    LUAU=/경로/luau python3 tests/run_movement_test.py
    (LUAU를 지정하지 않으면 PATH에서 `luau`를 찾습니다.)

Windows PowerShell 예:
    $env:LUAU = "C:\\Tools\\luau\\luau.exe"
    python tests\\run_movement_test.py
"""

from __future__ import annotations

import os
import pathlib
import re
import shutil
import subprocess
import sys

HERE = pathlib.Path(__file__).resolve().parent
ROOT = HERE.parent
SHARED = ROOT / "src" / "shared" / "PulseShared"
SERVER = ROOT / "src" / "server" / "PulseServer"
TEST_PATH = HERE / "movement_dash_test.luau"
COMBINED_PATH = HERE / "_combined_movement_test.luau"

PREAMBLE = r"""
-- ===== 자동 생성 파일 (run_movement_test.py). 직접 고치지 마세요. =====
-- Roblox 런타임 최소 스텁: warn, Vector3, CFrame, Enum, RaycastParams, 가짜 Instance, game/Workspace
warn = function(...)
	local parts = {}
	for i = 1, select("#", ...) do
		parts[i] = tostring(select(i, ...))
	end
	print("[WARN] " .. table.concat(parts, " "))
end

local Vector3Meta = {}
local v3
Vector3Meta.__index = function(v, key)
	if key == "Magnitude" then
		return math.sqrt(v.X * v.X + v.Y * v.Y + v.Z * v.Z)
	elseif key == "Unit" then
		local m = math.sqrt(v.X * v.X + v.Y * v.Y + v.Z * v.Z)
		if m == 0 then
			return v3(0, 0, 0)
		end
		return v3(v.X / m, v.Y / m, v.Z / m)
	end
	return Vector3Meta[key]
end
function v3(x, y, z)
	return setmetatable({ X = x or 0, Y = y or 0, Z = z or 0 }, Vector3Meta)
end
Vector3Meta.__add = function(a, b)
	return v3(a.X + b.X, a.Y + b.Y, a.Z + b.Z)
end
Vector3Meta.__sub = function(a, b)
	return v3(a.X - b.X, a.Y - b.Y, a.Z - b.Z)
end
Vector3Meta.__unm = function(a)
	return v3(-a.X, -a.Y, -a.Z)
end
Vector3Meta.__mul = function(a, b)
	if type(a) == "number" then
		return v3(a * b.X, a * b.Y, a * b.Z)
	elseif type(b) == "number" then
		return v3(a.X * b, a.Y * b, a.Z * b)
	end
	return v3(a.X * b.X, a.Y * b.Y, a.Z * b.Z)
end
Vector3Meta.__div = function(a, b)
	if type(b) == "number" then
		return v3(a.X / b, a.Y / b, a.Z / b)
	end
	return v3(a.X / b.X, a.Y / b.Y, a.Z / b.Z)
end
Vector3Meta.__eq = function(a, b)
	return a.X == b.X and a.Y == b.Y and a.Z == b.Z
end
Vector3Meta.__tostring = function(a)
	return string.format("(%.3f, %.3f, %.3f)", a.X, a.Y, a.Z)
end
function Vector3Meta:Dot(other)
	return self.X * other.X + self.Y * other.Y + self.Z * other.Z
end
function Vector3Meta:Cross(other)
	return v3(
		self.Y * other.Z - self.Z * other.Y,
		self.Z * other.X - self.X * other.Z,
		self.X * other.Y - self.Y * other.X
	)
end
function Vector3Meta:Lerp(other, alpha)
	return v3(
		self.X + (other.X - self.X) * alpha,
		self.Y + (other.Y - self.Y) * alpha,
		self.Z + (other.Z - self.Z) * alpha
	)
end
Vector3 = {
	new = v3,
	zero = v3(0, 0, 0),
	xAxis = v3(1, 0, 0),
	yAxis = v3(0, 1, 0),
	zAxis = v3(0, 0, 1),
}

local CFrameMeta = {}
CFrameMeta.__index = CFrameMeta
local function newCFrame(position, look)
	return setmetatable({ Position = position, LookVector = look or v3(0, 0, -1) }, CFrameMeta)
end
CFrameMeta.__add = function(cf, vec)
	return newCFrame(cf.Position + vec, cf.LookVector)
end
CFrameMeta.__sub = function(cf, vec)
	return newCFrame(cf.Position - vec, cf.LookVector)
end
-- 6.3: CFrame * CFrame 합성(코어 네온 링 기울기) — 스텁은 위치 합과 방향만 유지합니다.
CFrameMeta.__mul = function(a, b)
	return newCFrame(a.Position + b.Position, a.LookVector)
end
CFrame = {
	new = function(x, y, z)
		if type(x) == "table" then
			return newCFrame(x)
		end
		return newCFrame(v3(x or 0, y or 0, z or 0))
	end,
}

-- Enum.Material.Air → "Material.Air" 같은 문자열을 돌려주는 가짜 Enum
Enum = setmetatable({}, {
	__index = function(_, enumName)
		return setmetatable({}, {
			__index = function(_, itemName)
				return enumName .. "." .. itemName
			end,
		})
	end,
})

RaycastParams = {
	new = function()
		return {}
	end,
}

function newFakeInstance(className)
	local obj = { ClassName = className, Name = "", __children = {} }
	function obj:FindFirstChild(name)
		for _, child in ipairs(rawget(self, "__children") or {}) do
			if child.Name == name then
				return child
			end
		end
		return nil
	end
	function obj:FindFirstChildOfClass(wantedClass)
		for _, child in ipairs(rawget(self, "__children") or {}) do
			if child.ClassName == wantedClass then
				return child
			end
		end
		return nil
	end
	function obj:IsA(wantedClass)
		if wantedClass == self.ClassName or wantedClass == "Instance" then
			return true
		end
		if wantedClass == "BasePart" and (self.ClassName == "Part" or self.ClassName == "MeshPart") then
			return true
		end
		return false
	end
	function obj:Destroy() end
	function obj:SetAttribute() end
	setmetatable(obj, {
		__newindex = function(t, k, v)
			if k == "Parent" then
				rawset(t, "Parent", v)
				if type(v) == "table" then
					local kids = rawget(v, "__children")
					if kids == nil then
						kids = {}
						rawset(v, "__children", kids)
					end
					table.insert(kids, t)
				end
			else
				rawset(t, k, v)
			end
		end,
	})
	return obj
end

-- 가짜 Workspace: Raycast 기본값은 nil(맞는 벽 없음). 테스트가 함수를 바꿔 끼웁니다.
__workspace = {
	Raycast = function(_self, _origin, _direction, _params)
		return nil
	end,
}

game = {
	GetService = function(_self, serviceName)
		if serviceName == "ReplicatedStorage" then
			return { PulseShared = {} }
		elseif serviceName == "Workspace" then
			return __workspace
		end
		error("테스트 스텁에 없는 서비스: " .. tostring(serviceName))
	end,
}
"""

REQUIRE_REPLACEMENTS = [
    ("require(ReplicatedStorage.PulseShared.Config)", "__M.Config"),
    ("require(ReplicatedStorage.PulseShared.Constants)", "__M.Constants"),
    ("require(ReplicatedStorage.PulseShared.Types)", "__M.Types"),
    ("require(script.Parent.EnergyService)", "__M.EnergyService"),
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
    """--!strict 지시문과 export type을 제거해 함수 안에서 실행 가능한 원문으로 만든다."""
    lines = source.splitlines()
    if lines and lines[0].startswith("--!strict"):
        lines = lines[1:]
    text = "\n".join(lines)
    # 함수 스코프 안에서는 export type이 허용되지 않으므로 일반 type 선언으로 바꾼다.
    text = re.sub(r"^export type ", "type ", text, flags=re.MULTILINE)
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
    modules = [
        ("Types", SHARED / "Types.luau", False),
        ("Config", SHARED / "Config.luau", False),
        ("Constants", SHARED / "Constants.luau", False),
        ("EnergyService", SERVER / "EnergyService.luau", True),
        ("MovementService", SERVER / "MovementService.luau", True),
    ]
    parts = ["--!strict", "-- 자동 생성 파일 (run_movement_test.py). 직접 고치지 마세요.", PREAMBLE, "local __M = {}\n"]
    for name, path, replace_requires in modules:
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
