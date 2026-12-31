"""Шрифты интерфейса: те же буквы, но мельче при том же font_size (ближе к прежнему Caveat), чтобы не менять размеры на экранах.
python tools/fonts/fit_upm.py <исходный.ttf> <куда.ttf> <во сколько раз мельче>. Меняется одно число, unitsPerEm; лицензия OFL разрешает."""
import struct, sys
src, dst, k = sys.argv[1], sys.argv[2], float(sys.argv[3])
b = bytearray(open(src, "rb").read())
for i in range(struct.unpack(">H", b[4:6])[0]):
    tag, _, off, _ = struct.unpack(">4sIII", b[12 + i * 16:28 + i * 16])
    if tag == b"head":
        upm = struct.unpack(">H", b[off + 18:off + 20])[0]
        b[off + 18:off + 20] = struct.pack(">H", round(upm * k))
        print(dst, upm, "->", round(upm * k))
open(dst, "wb").write(b)
