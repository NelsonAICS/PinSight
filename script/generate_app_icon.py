#!/usr/bin/env python3
from __future__ import annotations

import math
import sys
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter, ImageFont


SIZE = 1024
SCALE = 2
W = SIZE * SCALE


def c(value: float) -> int:
    return round(value * SCALE)


def rgba(hex_color: str, alpha: int = 255) -> tuple[int, int, int, int]:
    hex_color = hex_color.lstrip("#")
    return (
        int(hex_color[0:2], 16),
        int(hex_color[2:4], 16),
        int(hex_color[4:6], 16),
        alpha,
    )


def mix(a: tuple[int, int, int, int], b: tuple[int, int, int, int], t: float) -> tuple[int, int, int, int]:
    t = max(0.0, min(1.0, t))
    return tuple(round(a[i] + (b[i] - a[i]) * t) for i in range(4))


def diagonal_gradient(size: tuple[int, int], start: str, end: str, alpha: int = 255) -> Image.Image:
    width, height = size
    a = rgba(start, alpha)
    b = rgba(end, alpha)
    img = Image.new("RGBA", size)
    px = img.load()
    denom = max(1, width + height - 2)
    for y in range(height):
        for x in range(width):
            px[x, y] = mix(a, b, (x + y) / denom)
    return img


def vertical_gradient(size: tuple[int, int], stops: list[tuple[float, str]]) -> Image.Image:
    width, height = size
    parsed = [(pos, rgba(color)) for pos, color in stops]
    img = Image.new("RGBA", size)
    draw = ImageDraw.Draw(img)
    for y in range(height):
        t = y / max(1, height - 1)
        left, right = parsed[0], parsed[-1]
        for idx in range(len(parsed) - 1):
            if parsed[idx][0] <= t <= parsed[idx + 1][0]:
                left, right = parsed[idx], parsed[idx + 1]
                break
        span = max(0.0001, right[0] - left[0])
        color = mix(left[1], right[1], (t - left[0]) / span)
        draw.line([(0, y), (width, y)], fill=color)
    return img


def paste_masked(base: Image.Image, layer: Image.Image, mask: Image.Image) -> None:
    masked = Image.new("RGBA", base.size, (0, 0, 0, 0))
    masked.alpha_composite(layer)
    masked.putalpha(mask)
    base.alpha_composite(masked)


def rounded_rect_mask(box: tuple[int, int, int, int], radius: int) -> Image.Image:
    mask = Image.new("L", (W, W), 0)
    ImageDraw.Draw(mask).rounded_rectangle(box, radius=radius, fill=255)
    return mask


def draw_shadow(base: Image.Image, mask: Image.Image, color: str, alpha: int, blur: int, offset: tuple[int, int]) -> None:
    shadow = Image.new("RGBA", base.size, rgba(color, alpha))
    shadow_alpha = mask.filter(ImageFilter.GaussianBlur(blur))
    if offset != (0, 0):
        moved = Image.new("L", base.size, 0)
        moved.paste(shadow_alpha, offset)
        shadow_alpha = moved
    shadow.putalpha(shadow_alpha)
    base.alpha_composite(shadow)


def add_round_line(mask: Image.Image, points: list[tuple[int, int]], width: int) -> None:
    draw = ImageDraw.Draw(mask)
    try:
        draw.line(points, fill=255, width=width, joint="curve")
    except TypeError:
        draw.line(points, fill=255, width=width)
    radius = width // 2
    for x, y in points:
        draw.ellipse((x - radius, y - radius, x + radius, y + radius), fill=255)


def font(size: int) -> ImageFont.FreeTypeFont:
    for candidate in (
        "/System/Library/Fonts/SFNS.ttf",
        "/System/Library/Fonts/HelveticaNeue.ttc",
        "/System/Library/Fonts/Supplemental/Arial Bold.ttf",
    ):
        path = Path(candidate)
        if path.exists():
            return ImageFont.truetype(str(path), size)
    return ImageFont.load_default()


def main() -> int:
    if len(sys.argv) != 2:
        print("usage: generate_app_icon.py OUTPUT_PNG", file=sys.stderr)
        return 2

    out = Path(sys.argv[1])
    base = Image.new("RGBA", (W, W), (0, 0, 0, 0))

    plate_box = (c(112), c(96), c(912), c(896))
    plate_mask = rounded_rect_mask(plate_box, c(192))
    plate = vertical_gradient(
        (W, W),
        [
            (0.0, "#FFFFFF"),
            (0.48, "#F5FAFF"),
            (1.0, "#EAF3FF"),
        ],
    )
    paste_masked(base, plate, plate_mask)

    line = ImageDraw.Draw(base)
    line.rounded_rectangle(plate_box, radius=c(192), outline=rgba("#FFFFFF", 230), width=c(3))
    line.rounded_rectangle((c(128), c(112), c(896), c(880)), radius=c(176), outline=rgba("#B9D7FF", 85), width=c(2))

    blue = diagonal_gradient((W, W), "#72C4FF", "#155DFF")

    scan_mask = Image.new("L", (W, W), 0)
    stroke = c(44)
    add_round_line(scan_mask, [(c(244), c(378)), (c(244), c(296)), (c(296), c(244)), (c(378), c(244))], stroke)
    add_round_line(scan_mask, [(c(646), c(244)), (c(728), c(244)), (c(780), c(296)), (c(780), c(378))], stroke)
    add_round_line(scan_mask, [(c(780), c(646)), (c(780), c(728)), (c(728), c(780)), (c(646), c(780))], stroke)
    add_round_line(scan_mask, [(c(378), c(780)), (c(296), c(780)), (c(244), c(728)), (c(244), c(646))], stroke)
    draw_shadow(base, scan_mask, "#1F6BFF", 52, c(18), (0, c(10)))
    paste_masked(base, blue, scan_mask)

    bubble_mask = rounded_rect_mask((c(314), c(360), c(686), c(618)), c(78))
    tail_mask = Image.new("L", (W, W), 0)
    ImageDraw.Draw(tail_mask).polygon([(c(432), c(604)), (c(382), c(704)), (c(532), c(618))], fill=255)
    bubble_mask = Image.composite(Image.new("L", (W, W), 255), bubble_mask, tail_mask)
    draw_shadow(base, bubble_mask, "#1F6BFF", 35, c(16), (0, c(12)))
    bubble = diagonal_gradient((W, W), "#58B8FF", "#236DFF")
    paste_masked(base, bubble, bubble_mask)

    content = ImageDraw.Draw(base)
    content.rounded_rectangle((c(404), c(446), c(582), c(474)), radius=c(14), fill=(255, 255, 255, 235))
    content.rounded_rectangle((c(404), c(506), c(530), c(534)), radius=c(14), fill=(255, 255, 255, 184))

    ai_mask = Image.new("L", (W, W), 0)
    ImageDraw.Draw(ai_mask).ellipse((c(530), c(486), c(778), c(734)), fill=255)
    draw_shadow(base, ai_mask, "#1F6BFF", 60, c(20), (0, c(14)))
    paste_masked(base, blue, ai_mask)
    content = ImageDraw.Draw(base)
    content.ellipse((c(530), c(486), c(778), c(734)), outline=(255, 255, 255, 210), width=c(14))
    content.ellipse((c(552), c(508), c(756), c(712)), outline=(255, 255, 255, 42), width=c(3))

    label_font = font(c(100))
    text = "AI"
    bbox = content.textbbox((0, 0), text, font=label_font)
    text_w = bbox[2] - bbox[0]
    text_h = bbox[3] - bbox[1]
    content.text((c(654) - text_w / 2, c(610) - text_h / 2 - c(10)), text, font=label_font, fill=(255, 255, 255, 255))

    base = base.resize((SIZE, SIZE), Image.Resampling.LANCZOS)
    out.parent.mkdir(parents=True, exist_ok=True)
    base.save(out)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
