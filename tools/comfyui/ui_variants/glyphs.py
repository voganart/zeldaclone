"""Знаки способностей: одна форма на все варианты, в каждом варианте свой материал. viewBox 64x64, только обводка."""
G = {
    "roll": '<path d="M5 52H34A20 20 0 1 0 14 32A12 12 0 0 0 38 32A7 7 0 0 0 25 31"/>',
    "jump": '<path d="M12 33L32 13L52 33"/><path d="M12 53L32 33L52 53"/>',
    "dash": '<path d="M36 13L56 32L36 51"/><path d="M6 32H53"/><path d="M14 19H30"/><path d="M14 45H30"/>',
    "slam": '<path d="M32 6V42"/><path d="M17 28L32 43L47 28"/><path d="M5 55H15"/><path d="M49 55H59"/><path d="M24 54L32 59L40 54"/>',
    "eye": '<path d="M5 33C16 15 48 15 59 33C48 51 16 51 5 33Z"/><circle cx="32" cy="33" r="8"/>',
    "eye_off": '<path d="M5 28C16 46 48 46 59 28"/><path d="M13 38L8 46"/><path d="M25 43L22 52"/><path d="M39 43L42 52"/><path d="M51 38L56 46"/>',
}


def svg(name, stroke, width=5, extra="", size=None):
    s = f'width="{size}" height="{size}"' if size else ""
    return (f'<svg class="g g-{name}" viewBox="0 0 64 64" {s} fill="none" stroke="{stroke}" stroke-width="{width}" '
            f'stroke-linecap="round" stroke-linejoin="round" {extra}>{G[name]}</svg>')
