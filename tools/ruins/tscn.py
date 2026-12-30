# Маленький писатель .tscn: внешние ресурсы, узлы, трансформы. Без зависимостей.
import math


def num(v):
    if isinstance(v, int):
        return str(v)
    s = "%.5g" % v if abs(v) < 1 else ("%.4f" % v).rstrip("0").rstrip(".")
    return "0" if s in ("-0", "") else s


def xform(x, y, z, yaw=0.0, scale=1.0, tilt=(0.0, 0.0)):
    """yaw в градусах, 0 — лицом в +Z, 90 — в +X; tilt — наклон вокруг x и z"""
    sx, sy, sz = scale if isinstance(scale, tuple) else (scale, scale, scale)
    a, p, r = math.radians(yaw), math.radians(tilt[0]), math.radians(tilt[1])
    cy, syw, cp, sp, cr, sr = math.cos(a), math.sin(a), math.cos(p), math.sin(p), math.cos(r), math.sin(r)
    # Y * X * Z
    m = [[cy * cr + syw * sp * sr, -cy * sr + syw * sp * cr, syw * cp],
         [cp * sr, cp * cr, -sp],
         [-syw * cr + cy * sp * sr, syw * sr + cy * sp * cr, cy * cp]]
    return [m[0][0] * sx, m[0][1] * sy, m[0][2] * sz, m[1][0] * sx, m[1][1] * sy, m[1][2] * sz, m[2][0] * sx, m[2][1] * sy, m[2][2] * sz, x, y, z]


def T(*args, **kw):
    return "Transform3D(%s)" % ", ".join(num(v) for v in xform(*args, **kw))


def V(x, y, z):
    return "Vector3(%s, %s, %s)" % (num(x), num(y), num(z))


class Scene:
    def __init__(self):
        self.ext = {}
        self.sub = []
        self.nodes = []
        self.names = {}
        self.tail = []

    def res(self, path, kind="PackedScene"):
        if path not in self.ext:
            self.ext[path] = (kind, "r%d" % (len(self.ext) + 1))
        return 'ExtResource("%s")' % self.ext[path][1]

    def add_sub(self, kind, name, body):
        self.sub.append('[sub_resource type="%s" id="%s"]\n%s\n' % (kind, name, body))
        return 'SubResource("%s")' % name

    def node(self, name, parent=".", kind=None, scene=None, groups=None, paths=None, props=None, index=None):
        """Возвращает путь узла. Повтор имени у одного родителя получает номер."""
        if index is None:
            taken = self.names.setdefault(parent, {})
            n = taken.get(name, 0) + 1
            taken[name] = n
            if n > 1:
                name = "%s%d" % (name, n)
                taken[name] = taken.get(name, 0) + 1
        h = '[node name="%s"' % name
        if kind:
            h += ' type="%s"' % kind
        if parent is not None:
            h += ' parent="%s"' % parent
        if index is not None:
            h += ' index="%d"' % index
        if groups:
            h += " groups=[%s]" % ", ".join('"%s"' % g for g in groups)
        if paths:
            h += " node_paths=PackedStringArray(%s)" % ", ".join('"%s"' % p for p in paths)
        if scene:
            h += " instance=%s" % self.res(scene)
        h += "]\n"
        for k, v in (props or {}).items():
            h += "%s = %s\n" % (k, v)
        self.nodes.append(h)
        return name if parent in (".", None) else parent + "/" + name

    def text(self):
        out = ["[gd_scene format=3 uid=\"uid://e1q2o5wpoj38\"]\n"]
        out += ['[ext_resource type="%s" path="%s" id="%s"]' % (k, p, i) for p, (k, i) in self.ext.items()]
        return "\n".join(out) + "\n\n" + "\n".join(self.sub) + "\n" + "\n".join(self.nodes) + "\n" + "\n".join(self.tail) + "\n"
