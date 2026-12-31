"""Полигон Титана: python tools/blockout/titan_test.py (F10 → «Титан», фазы 1–3)"""
from blockout import Level

L = Level("test_level/TitanTest", sky=("#3a1420", "#e0683a"), sun=("#ffd0a8", 1.0), fog=("#a04030", 0.003), ambient=("#d0a0a0", 0.7),
          script="res://levels/test_level/titan_test.gd")
L.start(0, 0.1, 24, yaw=180)
L.block("Porch", (0, 0, 22), (9, 1.5, 11), "#8d7f86", walk=True, group="Yard")
L.put("TitanArena", "res://entities/enemies/boss/titan/titan_arena.tscn", (0, 0, 0))
L.block("Exit", (0, 0, -22), (9, 1.5, 11), "#8d7f86", walk=True, group="Yard")
L.save()
