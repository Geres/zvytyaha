class_name BUnit
extends RefCounted
## Загін у бою (як об'єкт mk() у браузерній версії).

var t: String
var side: String
var c: int
var r: int
var mor := 0
var rk := 0
var dealt := 0
var count := 0
var n0 := 0
var top := 0
var shots := 0
var b_sp := 0
var b_d := 0
var b_a := 0
var b_i := 0       # тимчасова ініціатива (навичка героя)
var pet := false
var ret := false
var def := false
var wait := false
var mv := 0
var stun := 0
var poison_d := 0
var poison_n := 0
var drain_b := false
var marks := {}        # мітки для комбо заклинань: chill, burn, poison
var node

func _init(type: String, s: String, col: int, row: int, n: int, morale := 0) -> void:
	t = type; side = s; c = col; r = row; count = n; n0 = n; mor = morale
	top = hp_max()
	shots = int(Db.U[t].shots)

func hp_max() -> int:
	return int(Db.U[t].hp)

func total() -> int:
	if count <= 0:
		return 0
	return (count - 1) * hp_max() + top

func set_total(v: int) -> void:
	var hp := hp_max()
	if v <= 0:
		count = 0; top = 0
	else:
		count = int(ceil(float(v) / hp))
		top = v - (count - 1) * hp

var vname := ""   # почесне ім'я загону-ветерана
func name() -> String:
	return (Db.U[t].n + " «" + vname + "»") if vname != "" else Db.U[t].n

func has(a: String) -> bool:
	return Db.has_ab(t, a)
