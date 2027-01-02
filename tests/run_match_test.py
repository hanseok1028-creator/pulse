"""PULSE · 5단계 GRID 3D 맵 · 매치 시스템 · 로비/결과 검증 테스트 실행기.

Roblox Studio 없이 Luau CLI로 아래 모듈 원문을 그대로 읽어 하나의 청크로 합쳐 실행합니다.

  Types · Config · Constants · MapService ·
  EnergyService · MovementService · MatchService · ScoreService ·
  CombatService · ActionService · LobbyService · DataService

  · require(...) 문만 __M.xxx 참조로 바꿉니다(원문 수정 없음).
  · Roblox 런타임 최소 스텁(Vector3 · CFrame · Color3 · Enum · Instance.new 가짜 인스턴스 ·
    CollectionService 태그 · Workspace · Players · DataStoreService)을 함께 넣습니다.

사용법:
    LUAU=/경로/luau python3 tests/run_match_test.py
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
ROOT = HERE.parent
SHARED = ROOT / "src" / "shared" / "PulseShared"
SERVER = ROOT / "src" / "server" / "PulseServer"
TEST_PATH = HERE / "match_grid_test.luau"
COMBINED_PATH = HERE / "_combined_match_test.luau"

PREAMBLE = r"""
-- ===== 자동 생성 파일 (run_match_test.py). 직접 고치지 마세요. =====
-- Roblox 런타임 최소 스텁: warn, Vector3, CFrame, Color3, UDim2, UDim, Enum,
-- Instance.new 가짜 인스턴스, CollectionService, Workspace, Players, DataStoreService, game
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
	Angles = function(_rx, _ry, _rz)
		return newCFrame(v3(0, 0, 0))
	end,
}

Color3 = {}
function Color3.fromHex(hex)
	return { Hex = hex, R = 0, G = 0, B = 0 }
end
function Color3.new(r, g, b)
	return { R = r or 0, G = g or 0, B = b or 0 }
end
function Color3.fromRGB(r, g, b)
	return Color3.new((r or 0) / 255, (g or 0) / 255, (b or 0) / 255)
end

UDim2 = {
	new = function(xs, xo, ys, yo)
		return { X = { Scale = xs, Offset = xo }, Y = { Scale = ys, Offset = yo } }
	end,
	fromOffset = function(x, y)
		return { X = { Scale = 0, Offset = x }, Y = { Scale = 0, Offset = y } }
	end,
	fromScale = function(x, y)
		return { X = { Scale = x, Offset = 0 }, Y = { Scale = y, Offset = 0 } }
	end,
}
UDim = {
	new = function(s, o)
		return { Scale = s, Offset = o }
	end,
}

-- 6.2: MapService 로비 광장 SurfaceGui(CanvasSize = Vector2.new)용 최소 Vector2 스텁
if Vector2 == nil then
	Vector2 = {
		new = function(x, y)
			return { X = x or 0, Y = y or 0 }
		end,
		zero = { X = 0, Y = 0 },
	}
end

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

-- ── 가짜 Instance ──
-- _children · _attributes 를 실제 표로 두고, Parent 대입 시 부모의 _children에 등록합니다.
function newFakeInstance(className)
	local obj = { ClassName = className, Name = "", _children = {}, _attributes = {} }
	function obj:FindFirstChild(name, recursive)
		for _, child in ipairs(rawget(self, "_children")) do
			if child.Name == name then
				return child
			end
		end
		if recursive then
			for _, child in ipairs(rawget(self, "_children")) do
				local found = child:FindFirstChild(name, true)
				if found ~= nil then
					return found
				end
			end
		end
		return nil
	end
	function obj:FindFirstChildOfClass(wantedClass)
		for _, child in ipairs(rawget(self, "_children")) do
			if child.ClassName == wantedClass then
				return child
			end
		end
		return nil
	end
	function obj:GetChildren()
		return rawget(self, "_children")
	end
	function obj:IsA(wantedClass)
		if wantedClass == self.ClassName or wantedClass == "Instance" then
			return true
		end
		if wantedClass == "BasePart" and (self.ClassName == "Part" or self.ClassName == "MeshPart" or self.ClassName == "SpawnLocation") then
			return true
		end
		if wantedClass == "GuiObject" and (self.ClassName == "TextLabel" or self.ClassName == "Frame" or self.ClassName == "TextButton") then
			return true
		end
		return false
	end
	function obj:SetAttribute(key, value)
		rawget(self, "_attributes")[key] = value
	end
	function obj:GetAttribute(key)
		return rawget(self, "_attributes")[key]
	end
	function obj:Destroy()
		local parent = rawget(self, "Parent")
		if type(parent) == "table" then
			local kids = rawget(parent, "_children")
			if kids ~= nil then
				for i = #kids, 1, -1 do
					if kids[i] == self then
						table.remove(kids, i)
					end
				end
			end
		end
		rawset(self, "Parent", nil)
		rawset(self, "Destroyed", true)
	end
	setmetatable(obj, {
		__newindex = function(t, k, v)
			if k == "Parent" then
				local oldParent = rawget(t, "Parent")
				if type(oldParent) == "table" and oldParent ~= v then
					local oldKids = rawget(oldParent, "_children")
					if oldKids ~= nil then
						for i = #oldKids, 1, -1 do
							if oldKids[i] == t then
								table.remove(oldKids, i)
							end
						end
					end
				end
				rawset(t, "Parent", v)
				if type(v) == "table" and oldParent ~= v then
					if rawget(v, "_children") == nil then
						rawset(v, "_children", {})
					end
					table.insert(rawget(v, "_children"), t)
				end
			else
				rawset(t, k, v)
			end
		end,
	})
	return obj
end

Instance = {
	new = function(className)
		return newFakeInstance(className)
	end,
}

-- 가짜 CollectionService (태그 → 인스턴스 목록)
__collectionService = { _tags = {} }
function __collectionService:AddTag(instance, tag)
	local list = self._tags[tag]
	if list == nil then
		list = {}
		self._tags[tag] = list
	end
	for _, item in ipairs(list) do
		if item == instance then
			return
		end
	end
	table.insert(list, instance)
end
function __collectionService:RemoveTag(instance, tag)
	local list = self._tags[tag]
	if list == nil then
		return
	end
	for i = #list, 1, -1 do
		if list[i] == instance then
			table.remove(list, i)
		end
	end
end
function __collectionService:HasTag(instance, tag)
	local list = self._tags[tag]
	if list == nil then
		return false
	end
	for _, item in ipairs(list) do
		if item == instance then
			return true
		end
	end
	return false
end
function __collectionService:GetTagged(tag)
	return self._tags[tag] or {}
end
function __collectionService:GetTags(instance)
	local found = {}
	for tag, list in pairs(self._tags) do
		for _, item in ipairs(list) do
			if item == instance then
				table.insert(found, tag)
			end
		end
	end
	return found
end

-- 가짜 Workspace: 폴더·파트의 Parent로 쓰이고, FindFirstChild로 찾을 수 있습니다.
-- Raycast 기본값은 nil(맞는 벽 없음).
__workspace = { ClassName = "Workspace", Name = "Workspace", _children = {}, _attributes = {} }
-- 4단계: 가짜 Players 서비스 (CombatService가 접속 중인 플레이어 목록을 읽습니다)
__players = { _list = {}, GetPlayers = function(self) return self._list end }
function __workspace:FindFirstChild(name)
	for _, child in ipairs(rawget(self, "_children")) do
		if child.Name == name then
			return child
		end
	end
	return nil
end
function __workspace:FindFirstChildOfClass(wantedClass)
	for _, child in ipairs(rawget(self, "_children")) do
		if child.ClassName == wantedClass then
			return child
		end
	end
	return nil
end
function __workspace:Raycast(_origin, _direction, _params)
	return nil
end

game = {
	GetService = function(_self, serviceName)
		if serviceName == "ReplicatedStorage" then
			return { PulseShared = {} }
		elseif serviceName == "Workspace" then
			return __workspace
		elseif serviceName == "CollectionService" then
			return __collectionService
		elseif serviceName == "Players" then
			return __players
		elseif serviceName == "DataStoreService" then
			return { GetDataStore = function()
				error("테스트에서는 DataStore를 사용하지 않습니다")
			end }
		end
		error("테스트 스텁에 없는 서비스: " .. tostring(serviceName))
	end,
}
"""

REQUIRE_REPLACEMENTS = [
    ("require(ReplicatedStorage.PulseShared.Config)", "__M.Config"),
    ("require(ReplicatedStorage.PulseShared.Constants)", "__M.Constants"),
    ("require(ReplicatedStorage.PulseShared.Types)", "__M.Types"),
    ("require(script.Parent.MapService)", "__M.MapService"),
    ("require(script.Parent.EnergyService)", "__M.EnergyService"),
    ("require(script.Parent.MovementService)", "__M.MovementService"),
    ("require(script.Parent.MatchService)", "__M.MatchService"),
    ("require(script.Parent.ScoreService)", "__M.ScoreService"),
    ("require(script.Parent.CombatService)", "__M.CombatService"),
    ("require(script.Parent.LobbyService)", "__M.LobbyService"),
    ("require(script.Parent.DataService)", "__M.DataService"),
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
    parts = ["--!strict", "-- 자동 생성 파일 (run_match_test.py). 직접 고치지 마세요.", PREAMBLE, "local __M = {}\n"]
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
